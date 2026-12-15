import XCTest

/// 币安界面测试（下单与止盈）：夹具回放，不连真实服务器，更不会下单。
/// 下单类请求在夹具里按请求体应答：只有界面发出的请求体恰好是测试预期的那一份才回成功，别的回一个看得见的错误，
/// 所以「成功的提示出现了」就证明表单里选的数量与金额原样发了出去（键按字母排序、数字怎么写就怎么发）。
/// 数量与止盈价是 0.5 一格的滑块，两侧没有加减按钮；测试里经 `setSlider` 一格一格拖到位。
/// 夹具在回放时不会记住「下过单」：成功之后下一次轮询读到的仍是原来的状态，所以这里只核对提示与横幅，不核对之后的持仓。
/// `flat` 空仓；默认夹具是一多一空；`pending-order` 多头只有一张开仓单；`flat-unconfirmed`、`flat-refused`、`flat-lost`
/// 是空仓时开仓分别得到「不确定」「被拒绝」「没有回音」；`stale` 是数据中断（所有按钮停用并说明原因）。
final class BinanceTradeTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// quantityRange 是数量滑块的两头：最少 0.5 张，夹具里账户最多开 3 张；一格都是 0.5。
    private static let quantityRange = 0.5...3.0
    private static let step = 0.5

    // MARK: 开仓

    @MainActor
    func testTheOpenFormStartsAtOneLotWithNoProfitSlider() {
        let app = launch(.light, .standard, scenario: "flat")
        let quantity = item("binance.side.long.order.qty.value", in: app)
        XCTAssertTrue(quantity.waitForExistence(timeout: 12))
        XCTAssertEqual(quantity.label, "1 个，最多 3")
        XCTAssertFalse(item("binance.side.long.order.profit.value", in: app).exists)
        XCTAssertTrue(item("binance.side.long.order.price.open", in: app).exists)
        XCTAssertEqual(
            item("binance.side.long.order.qty.slider", in: app).value as? String, "1 张", "读屏软件读的是数量，不是百分比")
        for button in ["up", "down"] {
            XCTAssertFalse(item("binance.side.long.order.qty.\(button)", in: app).exists, "滑块两侧没有加减按钮")
        }
        XCTAssertTrue(app.buttons["做多挂单"].exists)
        XCTAssertTrue(app.buttons["做多挂单"].isEnabled)
        XCTAssertFalse(item("binance.side.long.order.reason", in: app).exists, "云服务允许下单，没有原因要说明")
        attachScreenshot("binance-order-open-light-standard")

        reveal(item("binance.side.short.order.qty.value", in: app), in: app)
        XCTAssertTrue(app.buttons["做空挂单"].exists, "空头有自己的表单，只开空头")
        attachScreenshot("binance-order-open-light-standard-short")
    }

    @MainActor
    func testTheSlidersGoByHalfALotAndStopAtTheEnds() {
        let app = launch(.light, .standard, scenario: "flat")
        let quantity = item("binance.side.long.order.qty.value", in: app)
        let quantitySlider = item("binance.side.long.order.qty.slider", in: app)
        XCTAssertTrue(quantity.waitForExistence(timeout: 12))

        setSlider(quantitySlider, to: 3, in: Self.quantityRange, step: Self.step)
        waitUntil(quantity, "label BEGINSWITH '3 个'", "数量拖到上限")
        XCTAssertEqual(quantitySlider.value as? String, "3 张")
        attachScreenshot("binance-order-sliders-max-light-standard")

        setSlider(quantitySlider, to: 0.5, in: Self.quantityRange, step: Self.step)
        waitUntil(quantity, "label BEGINSWITH '0.5 个'", "数量拖到下限")
        XCTAssertEqual(quantitySlider.value as? String, "0.5 张")
        attachScreenshot("binance-order-sliders-min-light-standard")
    }

    @MainActor
    func testOpeningALongAsksTwiceAndSendsWhatWasOnTheScreen() {
        let app = launch(.light, .standard, scenario: "flat")
        let quantity = item("binance.side.long.order.qty.value", in: app)
        XCTAssertTrue(quantity.waitForExistence(timeout: 12))

        setSlider(
            item("binance.side.long.order.qty.slider", in: app), to: 1.5, in: Self.quantityRange, step: Self.step)
        waitUntil(quantity, "label BEGINSWITH '1.5 个'", "数量动了一格")

        let start = app.buttons["做多挂单"]
        reveal(start, in: app)
        let startHeight = start.frame.height
        tapWhenSettled(start)
        let confirm = app.buttons["确认做多"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "第一步进入确认态")
        XCTAssertEqual(confirm.frame.height, startHeight, accuracy: 1, "确认态与开始态按钮同高，避免玻璃被裁切")
        XCTAssertTrue(app.buttons["取消"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "第一次点击只是进入确认态，还没有发请求")
        XCTAssertFalse(item("toast.error", in: app).exists)
        attachScreenshot("binance-order-confirm-light-standard")

        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头开仓单", in: app), "夹具只认 qty 1.5、tp_usd 12.0 的请求体")
        XCTAssertFalse(item("toast.error", in: app).exists)
        attachScreenshot("binance-order-sent-light-standard")
    }

    @MainActor
    func testBackingOutOfTheConfirmationSendsNothing() {
        let app = launch(.light, .standard, scenario: "flat")
        let start = app.buttons["做多挂单"]
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        tapWhenSettled(start)
        XCTAssertTrue(app.buttons["确认做多"].waitForExistence(timeout: 5))

        tapWhenSettled(app.buttons["取消"])
        XCTAssertTrue(app.buttons["做多挂单"].waitForExistence(timeout: 5), "取消之后复原")
        XCTAssertFalse(app.buttons["确认做多"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists)
        XCTAssertFalse(item("toast.error", in: app).exists)
    }

    @MainActor
    func testChangingTheOrderForgetsTheConfirmation() {
        let app = launch(.light, .standard, scenario: "flat")
        let start = app.buttons["做多挂单"]
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        tapWhenSettled(start)
        XCTAssertTrue(app.buttons["确认做多"].waitForExistence(timeout: 5))

        setSlider(
            item("binance.side.long.order.qty.slider", in: app), to: 1.5, in: Self.quantityRange, step: Self.step)

        XCTAssertTrue(app.buttons["做多挂单"].waitForExistence(timeout: 5), "改了数量，旧的「是」作废，要重新确认")
        XCTAssertFalse(app.buttons["确认做多"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    @MainActor
    func testTheOpenFormInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "flat")
        XCTAssertTrue(item("binance.side.long.order.qty.value", in: dark).waitForExistence(timeout: 12))
        tapWhenSettled(dark.buttons["做多挂单"])
        XCTAssertTrue(dark.buttons["确认做多"].waitForExistence(timeout: 5))
        attachScreenshot("binance-order-confirm-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "flat")
        XCTAssertTrue(item("binance.side.long.order.qty.value", in: large).waitForExistence(timeout: 12))
        let slider = item("binance.side.long.order.qty.slider", in: large)
        reveal(slider, in: large)
        XCTAssertTrue(slider.isHittable, "大字号下滑块仍在屏幕上、点得到")
        attachScreenshot("binance-order-open-light-xl")
        let start = large.buttons["做多挂单"]
        reveal(start, in: large)
        attachScreenshot("binance-order-open-light-xl-button")
    }

    // MARK: 挂单价格弹层

    /// 弹层只有半屏：输入框紧挨着标题往下排，不能在剩下的空白里居中；确认在导航栏里，数字键盘盖不到它。
    @MainActor
    func testTheLimitPriceSheetStartsAtTheTopAndKeepsDoneOutOfTheKeyboard() {
        let app = launch(.light, .standard, scenario: "flat")
        let open = item("binance.side.long.order.price.open", in: app)
        reveal(open, in: app)
        tapWhenSettled(open)

        let sheet = item("binance.side.long.order.price.sheet", in: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        let field = app.textFields["binance.side.long.order.price.field"]
        let done = app.buttons["binance.side.long.order.price.done"]
        let clear = app.buttons["binance.side.long.order.price.clear"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertLessThan(field.frame.minY - sheet.frame.minY, 130, "输入框紧挨着标题，不在空白里居中")
        XCTAssertLessThan(done.frame.maxY, field.frame.minY, "「完成」在导航栏里，输入框的上面")
        XCTAssertGreaterThan(done.frame.midX, app.frame.width / 2, "「完成」在导航栏右边")
        XCTAssertFalse(clear.exists, "框里还没有字，没有清除键")
        attachScreenshot("binance-limit-price-sheet-light-standard")

        tapWhenSettled(field)
        field.typeText("604.4")
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "有字之后框里出现清除键")
        XCTAssertLessThanOrEqual(clear.frame.maxX, field.frame.maxX + 50, "清除键在框的右端")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1, "键盘起来之后输入框仍在它上面")
        }
        XCTAssertTrue(done.isHittable, "键盘起来之后「完成」仍点得到")
        attachScreenshot("binance-limit-price-sheet-typing-light-standard")

        tapWhenSettled(clear)
        XCTAssertEqual(field.value as? String, field.placeholderValue, "清除键把框清空，露出占位")
        XCTAssertFalse(clear.exists, "清空之后清除键收起")
        tapWhenSettled(field)
        field.typeText("604.4")

        tapWhenSettled(done)
        let value = item("binance.side.long.order.price.value", in: app)
        XCTAssertTrue(value.waitForExistence(timeout: 5), "填好的价格写在表单标题行旁边")
        XCTAssertEqual(value.label, "604.40")
        XCTAssertFalse(sheet.exists, "点「完成」收起弹层")
    }

    @MainActor
    func testTheLimitPriceSheetInDarkAndLarge() {
        let dark = launch(.dark, .standard, scenario: "flat")
        let darkOpen = item("binance.side.long.order.price.open", in: dark)
        reveal(darkOpen, in: dark)
        tapWhenSettled(darkOpen)
        XCTAssertTrue(dark.textFields["binance.side.long.order.price.field"].waitForExistence(timeout: 5))
        attachScreenshot("binance-limit-price-sheet-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl, scenario: "flat")
        let largeOpen = item("binance.side.long.order.price.open", in: large)
        reveal(largeOpen, in: large)
        tapWhenSettled(largeOpen)
        let field = large.textFields["binance.side.long.order.price.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(field.isHittable, "大字号下输入框仍在屏幕上")
        attachScreenshot("binance-limit-price-sheet-light-xl")
    }

    // MARK: 加仓

    @MainActor
    func testAddingHasNoTargetSliderAndSendsOnlyTheQuantity() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let quantity = item("binance.side.long.order.qty.value", in: app)
        reveal(quantity, in: app)
        XCTAssertEqual(quantity.label, "1 个，最多 3")
        XCTAssertFalse(item("binance.side.long.order.profit.value", in: app).exists, "加仓沿用持仓的止盈目标，没有盈利滑块")
        attachScreenshot("binance-add-light-standard")

        let start = app.buttons["多头加仓挂单"]
        reveal(start, in: app)
        tapWhenSettled(start)
        let confirm = app.buttons["确认多头加仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "确认键只写动作")
        attachScreenshot("binance-add-confirm-light-standard")

        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头加仓单", in: app), "夹具只认只带 qty 与 side 的请求体")
    }

    @MainActor
    func testAddingWithAnotherQuantity() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let quantity = item("binance.side.long.order.qty.value", in: app)
        let slider = item("binance.side.long.order.qty.slider", in: app)
        reveal(slider, in: app)

        setSlider(slider, to: 1.5, in: Self.quantityRange, step: Self.step)
        waitUntil(quantity, "label BEGINSWITH '1.5 个'", "数量动了一格")

        let start = app.buttons["多头加仓挂单"]
        reveal(start, in: app)
        tapWhenSettled(start)
        let confirm = app.buttons["确认多头加仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "确认键只写动作")
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头加仓单", in: app), "夹具只认 qty 1.5 的请求体")
    }

    // MARK: 止盈价

    @MainActor
    func testMovingTheTakeProfitPrice() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let value = item("binance.side.long.tp.value", in: app)
        reveal(value, in: app)
        XCTAssertEqual(value.label, "当前 615.20")
        XCTAssertEqual(item("binance.side.long.tp.lo", in: app).label, "613.00")
        XCTAssertEqual(item("binance.side.long.tp.hi", in: app).label, "622.00")
        let slider = item("binance.side.long.tp.slider", in: app)
        center(slider, in: app)
        XCTAssertEqual(slider.value as? String, "615.00", "止盈单挂在 615.20，滑块站在离它最近的一格")
        let apply = app.buttons["binance.side.long.tp.apply"]
        XCTAssertEqual(apply.label, "改止盈价")
        XCTAssertFalse(apply.isEnabled, "没拖过，没有东西可改")
        attachScreenshot("binance-tp-light-standard")

        setSlider(slider, to: 616, in: 613...622, step: Self.step)
        waitUntil(value, "label == '616.00（高于现价 3.66）'", "拖到 616.00：写选中的价格与离现价多远")
        XCTAssertEqual(apply.label, "改止盈价为 616.00")
        XCTAssertTrue(apply.isEnabled)
        attachScreenshot("binance-tp-picked-light-standard")

        tapWhenSettled(apply)
        XCTAssertTrue(waitForToast("success", containing: "已把多头的止盈价改为 616.00", in: app), "夹具只认 tp_price 616.00 的请求体")
    }

    @MainActor
    func testATakeProfitOutOfReachStandsAtTheNearEndAndSaysWhereItReallyIs() {
        let app = launch(.light, .standard)
        openDetails(of: "short", in: app)
        let value = item("binance.side.short.tp.value", in: app)
        reveal(value, in: app)
        XCTAssertEqual(value.label, "当前 598.00", "读数是止盈单真实的价格")
        XCTAssertEqual(item("binance.side.short.tp.lo", in: app).label, "602.50")
        XCTAssertEqual(item("binance.side.short.tp.hi", in: app).label, "607.50")
        XCTAssertEqual(item("binance.side.short.tp.slider", in: app).value as? String, "602.50", "够不着的价格，滑块停在近的一头")
        attachScreenshot("binance-tp-short-light-standard")
    }

    @MainActor
    func testTheTakeProfitInDarkAndLarge() {
        let dark = launch(.dark, .standard)
        openDetails(of: "long", in: dark)
        let value = item("binance.side.long.tp.value", in: dark)
        reveal(value, in: dark)
        let slider = item("binance.side.long.tp.slider", in: dark)
        center(slider, in: dark)
        setSlider(slider, to: 615.5, in: 613...622, step: Self.step)
        waitUntil(value, "label BEGINSWITH '615.50'", "拖了一格")
        attachScreenshot("binance-tp-picked-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        openDetails(of: "long", in: large)
        reveal(item("binance.side.long.tp.value", in: large), in: large)
        attachScreenshot("binance-tp-light-xl")
    }

    // MARK: 一键平仓

    @MainActor
    func testClosingAPositionAtOnce() {
        let app = launch(.light, .standard)
        openDetails(of: "long", in: app)
        let close = app.buttons["binance.side.long.tp.close"]
        reveal(close, in: app)
        XCTAssertEqual(close.label, "一键平仓")
        XCTAssertTrue(close.isEnabled)
        XCTAssertTrue(app.buttons["binance.side.long.tp.apply"].exists, "它与「改止盈价」并排")
        attachScreenshot("binance-close-light-standard")

        tapWhenSettled(close)
        XCTAssertTrue(waitForToast("success", containing: "已挂出多头平仓单", in: app), "夹具只认只带 side 的请求体，一步到位、没有二次确认")
        XCTAssertFalse(item("toast.error", in: app).exists)
        XCTAssertFalse(item("binance.uncertain.title", in: app).exists)
    }

    @MainActor
    func testEveryPositionHasItsOwnCloseButton() {
        let app = launch(.light, .standard)
        openDetails(of: "short", in: app)
        let close = app.buttons["binance.side.short.tp.close"]
        reveal(close, in: app)
        XCTAssertEqual(close.label, "一键平仓")
        XCTAssertTrue(close.isEnabled)
        XCTAssertFalse(item("binance.side.short.tp.reason", in: app).exists, "云服务允许，没有原因要说明")
        attachScreenshot("binance-close-light-standard-short")
    }

    @MainActor
    func testTheCloseButtonInDarkAndLarge() {
        let dark = launch(.dark, .standard)
        openDetails(of: "long", in: dark)
        reveal(dark.buttons["binance.side.long.tp.close"], in: dark)
        attachScreenshot("binance-close-dark-standard")
        dark.terminate()

        let large = launch(.light, .xl)
        openDetails(of: "long", in: large)
        let close = large.buttons["binance.side.long.tp.close"]
        reveal(close, in: large)
        XCTAssertTrue(close.isHittable, "大字号下两个按钮折成两行，一键平仓仍点得到")
        attachScreenshot("binance-close-light-xl")
    }

    @MainActor
    func testWhileAnEntryWaitsTheCloseButtonIsOffAndSaysWhy() {
        let app = launch(.light, .standard, scenario: "pending-order")
        openDetails(of: "short", in: app)
        let close = app.buttons["binance.side.short.tp.close"]
        reveal(close, in: app)
        XCTAssertFalse(close.isEnabled)
        XCTAssertFalse(app.buttons["binance.side.short.tp.apply"].isEnabled)
        let reason = item("binance.side.short.tp.reason", in: app)
        XCTAssertTrue(reason.exists)
        XCTAssertEqual(reason.label, "空头有一张开仓单还没成交（或正在核实），请等它成交，或先撤销")
        attachScreenshot("binance-close-pending-light-standard")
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
        XCTAssertFalse(app.buttons["binance.side.long.tp.close"].isEnabled, "数据中断时一键平仓也不能点")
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
    /// 点第一下之前就把按钮拖到空档中间：点下去之后它换成确认的样子、会长高，十秒内不点就自动复原，不能再留时间给滚动。
    @MainActor
    private func openALong(in app: XCUIApplication) {
        let start = app.buttons["做多挂单"]
        center(start, in: app)
        tapWhenSettled(start)
        let confirm = app.buttons["确认做多"]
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

    /// tabBarClearance 是屏幕底部要让出来的高度：悬浮的标签栏盖着最下面约 133 pt，再留一点余量。
    private static let tabBarClearance: CGFloat = 150

    /// center 把页面拖到元素落在「导航栏之下、标签栏之上」那段空档的中间。
    /// 被标签栏压着的元素点下去会落在标签栏上；紧贴着标签栏的滑块，读数一换行、整页往下挪一点，也会被压住。
    /// 手指按在最左边的空白处：空仓的页面里有两排滑块，从屏幕中间起拖会落在滑块上，页面纹丝不动；
    /// 拖完停一会儿不放手，免得带出惯性滑过头。页面已经到头、元素再也挪不动时就算了。
    @MainActor
    private func center(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 6) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        let height = app.frame.height
        let top = height * 0.16
        let bottom = height - Self.tabBarClearance
        let middle = (top + bottom) / 2
        let band = bottom - top
        var last = element.frame.midY
        for _ in 0..<attempts {
            let delta = element.frame.midY - middle
            if abs(delta) <= band * 0.2 { return }
            let travel = max(-band * 0.7, min(band * 0.7, delta))
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: (middle + travel / 2) / height))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: (middle - travel / 2) / height))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            let now = element.frame.midY
            if abs(now - last) < 1 { return }
            last = now
        }
    }
}
