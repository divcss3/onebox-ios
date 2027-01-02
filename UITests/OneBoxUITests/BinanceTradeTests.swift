import XCTest

final class BinanceTradeTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testBuyLong() {
        let app = launchTool("binance", .light, scenario: "flat")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let qty = app.textFields["binance.order.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        XCTAssertEqual(qty.value as? String, "10", "默认回显交易对的默认下单数量")
        let buy = app.buttons["买入做多 (Maker)"]
        XCTAssertTrue(buy.waitForExistence(timeout: 8))
        tapWhenSettled(buy)
        XCTAssertTrue(waitForToast("success", containing: "已挂出买入做多委托", in: app))
        XCTAssertTrue(waitForDisappearance(of: qty), "下单成功后关闭弹层")
        XCTAssertTrue(app.descendants(matching: .any)["toast.success"].isHittable, "提示浮在页面与弹层之上")
    }

    @MainActor
    func testFailedOrderKeepsSheetAndShowsToastAboveIt() {
        let app = launchTool("binance", .light, scenario: "flat-refused")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let qty = app.textFields["binance.order.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(app.buttons["买入做多 (Maker)"])
        XCTAssertTrue(waitForToast("error", containing: "币安的数据已经超过 10 秒没更新", in: app))
        XCTAssertTrue(qty.exists, "下单失败保留弹层与输入")
        XCTAssertTrue(app.descendants(matching: .any)["toast.error"].isHittable, "报错提示浮在弹层之上")
        attachScreenshot("binance-order-error-toast-light-standard")
    }

    @MainActor
    func testBuyLongWithLimitPrice() {
        let app = launchTool("binance", .light, scenario: "flat")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let qty = app.textFields["binance.order.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        let price = app.textFields["binance.order.price"]
        XCTAssertTrue(price.waitForExistence(timeout: 8))
        tapWhenSettled(price)
        price.typeText("499.50")
        attachScreenshot("binance-order-price-filled-light-standard")
        let buy = app.buttons["买入做多 (Maker)"]
        XCTAssertTrue(buy.waitForExistence(timeout: 8))
        tapWhenSettled(buy)
        XCTAssertTrue(waitForToast("success", containing: "已挂出买入做多委托", in: app))
    }

    @MainActor
    func testOrderQuantityIsRequired() {
        let app = launchTool("binance", .light, scenario: "flat")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let qty = app.textFields["binance.order.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(qty)
        qty.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        XCTAssertTrue(app.staticTexts["请输入有效的数字"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.buttons["买入做多 (Maker)"].isEnabled, "数量必填，清空后不能下单")
        XCTAssertFalse(app.buttons["卖出做空 (Maker)"].isEnabled)
        attachScreenshot("binance-order-qty-required-light-standard")
    }

    @MainActor
    func testClosePositionTwoStep() {
        let app = launchTool("binance", .light)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertFalse(card.buttons["一键平仓"].exists, "一键平仓在仓位详情里面")
        XCTAssertFalse(card.buttons["平仓"].exists, "手动平仓也在仓位详情里面")
        reveal(card, in: app)
        tapWhenSettled(card)
        let close = card.buttons["一键平仓"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        reveal(close, in: app)
        tapWhenSettled(close)
        let confirm = card.buttons["确认平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        reveal(confirm, in: app)
        confirm.tap()
        XCTAssertTrue(waitForToast("success", containing: "已挂出平仓委托", in: app))
    }

    @MainActor
    func testCancelOrder() {
        let app = launchTool("binance", .light)
        selectOrders(app)
        let card = app.descendants(matching: .any)["binance.order.o123456"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        let cancel = app.buttons["binance.order.o123456.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 8), "撤单按钮在卡片右上角常显")
        XCTAssertEqual(cancel.label, "撤单")
        tapWhenSettled(cancel)
        XCTAssertTrue(waitForToast("success", containing: "已撤销委托", in: app))
    }

    @MainActor
    func testOrdersTabLight() {
        let app = launchTool("binance", .light)
        selectOrders(app)
        let card = app.descendants(matching: .any)["binance.order.o123456"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["binance.order.o123456.cancel"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["binance.order.o123456.editPrice"].exists)
        attachScreenshot("binance-orders-light-standard")
    }

    @MainActor
    func testPositionExpandedLight() {
        let app = launchTool("binance", .light)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertEqual(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.fundingFee"].label, "资金费 -$0.51")
        reveal(card, in: app)
        tapWhenSettled(card)
        XCTAssertTrue(card.buttons["一键平仓"].waitForExistence(timeout: 5))
        XCTAssertFalse(card.buttons["平仓"].exists, "详情里不再有单独的平仓按钮")
        XCTAssertTrue(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.liquidation"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.descendants(matching: .any)["binance.position.QQQUSDT-long.last"].label, "505.00")
        XCTAssertTrue(app.descendants(matching: .any)["binance.position.QQQUSDT-long.stopLoss"].exists)
        XCTAssertEqual(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.fundingRate"].label, "+0.0100%")
        XCTAssertEqual(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.fundingFeeDetail"].label, "-$0.51")
        let countdown = app.descendants(matching: .any)["binance.position.QQQUSDT-long.fundingCountdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 2))
        XCTAssertEqual(countdown.label.count, 8)
        reveal(app.descendants(matching: .any)["binance.position.QQQUSDT-long.fundingFeeDetail"], in: app)
        attachScreenshot("binance-position-expanded-light-standard")
    }

    @MainActor
    func testPositionExpandedDark() {
        let app = launchTool("binance", .dark)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        reveal(card, in: app)
        tapWhenSettled(card)
        XCTAssertTrue(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.liquidation"].waitForExistence(timeout: 8))
        reveal(app.descendants(matching: .any)["binance.position.QQQUSDT-long.fundingFeeDetail"], in: app)
        attachScreenshot("binance-position-expanded-dark-standard")
    }

    @MainActor
    func testStopLossFormSavesNegativeLossAmount() {
        let app = launchTool("binance", .light)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        reveal(card, in: app)
        tapWhenSettled(card)
        let stop = app.descendants(matching: .any)["binance.position.QQQUSDT-long.stopLoss"]
        reveal(stop, in: app)
        tapWhenSettled(stop)
        XCTAssertTrue(
            app.descendants(matching: .any)["binance.stopLoss.form"].waitForExistence(timeout: 8))
        XCTAssertFalse(card.buttons["一键平仓"].exists, "表单展开时不显示一键平仓")
        XCTAssertFalse(card.buttons["取消"].exists, "表单没有取消按钮")
        let input = app.textFields["binance.stopLoss.amount"]
        XCTAssertTrue(waitForHittable(input), "展开后自动滚到止损表单可见")
        let submit = app.descendants(matching: .any)["binance.stopLoss.submit"]
        XCTAssertTrue(waitForHittable(submit), "保存按钮在屏幕内可见")
        tapWhenSettled(input)
        // 末尾的换行是键盘上的「完成」：收起键盘，保存按钮才不会被盖住。
        input.typeText("100\n")
        attachScreenshot("binance-stop-loss-light-standard")
        reveal(submit, in: app)
        tapWhenSettled(submit)
        XCTAssertTrue(waitForToast("success", containing: "已设置止损价", in: app))
        XCTAssertTrue(waitForDisappearance(of: app.descendants(matching: .any)["binance.stopLoss.form"]))
    }

    @MainActor
    func testManualCloseTwoStep() {
        let app = launchTool("binance", .light)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertFalse(card.buttons["平仓"].exists, "平仓在仓位详情里面")
        reveal(card, in: app)
        tapWhenSettled(card)
        let orderPrice = app.descendants(matching: .any)["binance.position.QQQUSDT-long.orderPrice"]
        reveal(orderPrice, in: app)
        tapWhenSettled(orderPrice)
        XCTAssertTrue(app.descendants(matching: .any)["binance.manualClose.form"].waitForExistence(timeout: 8))
        XCTAssertFalse(card.buttons["一键平仓"].exists, "表单展开时不显示一键平仓")
        XCTAssertFalse(card.buttons["取消"].exists, "表单没有取消按钮")
        XCTAssertFalse(app.staticTexts["只挂 Maker 限价单，不会立即成交。"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["binance.manualClose.last"].exists)
        XCTAssertEqual(app.textFields["binance.manualClose.price"].value as? String, "506.51")
        XCTAssertFalse(app.staticTexts["标记价"].exists)
        let submit = app.buttons["挂单平仓"]
        XCTAssertTrue(waitForHittable(submit), "展开后自动把平仓表单滚到可见位置")
        attachScreenshot("binance-manual-close-light-standard")
        tapWhenSettled(submit)
        let confirm = app.buttons["确认挂单平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        reveal(confirm, in: app)
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出平仓委托", in: app))
        XCTAssertTrue(waitForDisappearance(of: app.descendants(matching: .any)["binance.manualClose.form"]))
    }

    @MainActor
    func testModifyOrderPriceInline() {
        let app = launchTool("binance", .light)
        selectOrders(app)
        let card = app.descendants(matching: .any)["binance.order.o123456"]
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        let price = app.descendants(matching: .any)["binance.order.o123456.editPrice"]
        XCTAssertTrue(price.waitForExistence(timeout: 8))
        tapWhenSettled(price)
        let form = app.descendants(matching: .any)["binance.modify.form"]
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        XCTAssertFalse(app.navigationBars["修改委托价格"].exists, "改单不再显示弹窗")
        XCTAssertEqual(app.descendants(matching: .any)["binance.modify.last"].label, "505.00")
        XCTAssertEqual(app.textFields["binance.modify.value"].value as? String, "506.51")
        XCTAssertTrue(app.staticTexts["最新价"].exists)
        attachScreenshot("binance-modify-order-light-standard")
        let submit = app.descendants(matching: .any)["binance.modify.submit"]
        reveal(submit, in: app)
        tapWhenSettled(submit)
        XCTAssertTrue(waitForToast("success", containing: "已修改委托", in: app))
        XCTAssertTrue(waitForDisappearance(of: form))
    }

    @MainActor
    func testModifyOrderQuantityInline() {
        let app = launchTool("binance", .light)
        selectOrders(app)
        let qty = app.descendants(matching: .any)["binance.order.o123456.editQty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(qty)
        let form = app.descendants(matching: .any)["binance.modify.form"]
        XCTAssertTrue(form.waitForExistence(timeout: 8))
        XCTAssertEqual(app.textFields["binance.modify.value"].value as? String, "10")
        XCTAssertEqual(app.descendants(matching: .any)["binance.modify.last"].label, "505.00")
        XCTAssertTrue(app.staticTexts["最新价"].exists)
        // 再点数量收起内联表单，不出发改单弹窗。
        tapWhenSettled(qty)
        XCTAssertTrue(waitForDisappearance(of: form))
    }

    @MainActor
    func testOrderPriceAlwaysOpensManualClose() {
        let app = launchTool("binance", .light)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        reveal(card, in: app)
        tapWhenSettled(card)
        let price = app.descendants(matching: .any)["binance.position.QQQUSDT-long.orderPrice"]
        reveal(price, in: app)
        tapWhenSettled(price)
        XCTAssertTrue(app.descendants(matching: .any)["binance.manualClose.form"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["只挂 Maker 限价单，不会立即成交。"].exists)
        XCTAssertFalse(card.buttons["一键平仓"].exists)
        reveal(price, in: app)
        tapWhenSettled(price)
        XCTAssertTrue(waitForDisappearance(of: app.descendants(matching: .any)["binance.manualClose.form"]))
        XCTAssertTrue(card.buttons["一键平仓"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func waitForHittable(_ element: XCUIElement, timeout: TimeInterval = 3) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.isHittable { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return element.exists && element.isHittable
    }

    @MainActor
    private func selectOrders(_ app: XCUIApplication) {
        let button = app.segmentedControls["binance.tab"].buttons["当前委托 2"]
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        tapWhenSettled(button)
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 14) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable {
            scrollPage(app, towardsTop: element.frame.midY < app.frame.midY)
        }
    }

    @MainActor
    private func scrollPage(_ app: XCUIApplication, towardsTop: Bool) {
        let from = CGVector(dx: 0.02, dy: towardsTop ? 0.3 : 0.8)
        let to = CGVector(dx: 0.02, dy: towardsTop ? 0.8 : 0.3)
        app.coordinate(withNormalizedOffset: from).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
    }
}
