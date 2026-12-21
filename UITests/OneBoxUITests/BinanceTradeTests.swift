import XCTest

final class BinanceTradeTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testBuyLongTwoStep() {
        let app = launchTool("binance", .light, .standard, scenario: "flat")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let qty = app.textFields["binance.order.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        XCTAssertEqual(qty.value as? String, "10", "默认回显交易对的默认下单数量")
        let buy = app.buttons["买入做多 (Maker)"]
        XCTAssertTrue(buy.waitForExistence(timeout: 8))
        tapWhenSettled(buy)
        let confirm = app.buttons["确认买入做多"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出买入做多委托", in: app))
        XCTAssertTrue(waitForDisappearance(of: qty), "下单成功后关闭弹层")
        XCTAssertTrue(app.descendants(matching: .any)["toast.success"].isHittable, "提示浮在页面与弹层之上")
    }

    @MainActor
    func testFailedOrderKeepsSheetAndShowsToastAboveIt() {
        let app = launchTool("binance", .light, .standard, scenario: "flat-refused")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let qty = app.textFields["binance.order.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(app.buttons["买入做多 (Maker)"])
        let confirm = app.buttons["确认买入做多"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("error", containing: "币安的数据已经超过 10 秒没更新", in: app))
        XCTAssertTrue(qty.exists, "下单失败保留弹层与输入")
        XCTAssertTrue(app.descendants(matching: .any)["toast.error"].isHittable, "报错提示浮在弹层之上")
        attachScreenshot("binance-order-error-toast-light-standard")
    }

    @MainActor
    func testBuyLongWithLimitPrice() {
        let app = launchTool("binance", .light, .standard, scenario: "flat")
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
        let confirm = app.buttons["确认买入做多"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出买入做多委托", in: app))
    }

    @MainActor
    func testOrderQuantityIsRequired() {
        let app = launchTool("binance", .light, .standard, scenario: "flat")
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
    func testOrderFieldsDarkAccessibilityXL() {
        let app = launchTool("binance", .dark, .xl, scenario: "flat")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.price"])
        let price = app.textFields["binance.order.price"]
        XCTAssertTrue(price.waitForExistence(timeout: 8))
        reveal(price, in: app)
        attachScreenshot("binance-order-fields-dark-xl")
    }

    @MainActor
    func testClosePositionTwoStep() {
        let app = launchTool("binance", .light, .standard)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertFalse(card.buttons["一键平仓"].exists, "一键平仓在仓位详情里面")
        let toggle = app.descendants(matching: .any)["binance.position.QQQUSDT-long.details.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        let close = card.buttons["一键平仓"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        reveal(close, in: app)
        tapWhenSettled(close)
        let confirm = card.buttons["确认平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出平仓委托", in: app))
    }

    @MainActor
    func testCancelOrder() {
        let app = launchTool("binance", .light, .standard)
        selectOrders(app)
        let cancel = app.buttons["撤单"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        tapWhenSettled(cancel)
        XCTAssertTrue(waitForToast("success", containing: "已撤销委托", in: app))
    }

    @MainActor
    func testOrdersTabLight() {
        let app = launchTool("binance", .light, .standard)
        selectOrders(app)
        XCTAssertTrue(app.buttons["撤单"].firstMatch.waitForExistence(timeout: 8))
        attachScreenshot("binance-orders-light-standard")
    }

    @MainActor
    func testPositionExpandedLight() {
        let app = launchTool("binance", .light, .standard)
        let toggle = app.descendants(matching: .any)["binance.position.QQQUSDT-long.details.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertTrue(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.liquidation"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.descendants(matching: .any)["binance.position.QQQUSDT-long.last"].label, "505.00")
        attachScreenshot("binance-position-expanded-light-standard")
    }

    @MainActor
    func testPositionExpandedDark() {
        let app = launchTool("binance", .dark, .standard)
        let toggle = app.descendants(matching: .any)["binance.position.QQQUSDT-long.details.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertTrue(
            app.descendants(matching: .any)["binance.position.QQQUSDT-long.liquidation"].waitForExistence(timeout: 8))
        attachScreenshot("binance-position-expanded-dark-standard")
    }

    @MainActor
    func testPositionExpandedAccessibilityXL() {
        let app = launchTool("binance", .light, .xl)
        let toggle = app.descendants(matching: .any)["binance.position.QQQUSDT-long.details.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        let liquidation = app.descendants(matching: .any)["binance.position.QQQUSDT-long.liquidation"]
        // 最大字号下详情是单列，最后一格在惰性网格里还没有进无障碍树，往下滚到它出现。
        for _ in 0..<8 where !liquidation.exists {
            scrollPage(app, towardsTop: false)
        }
        XCTAssertTrue(liquidation.waitForExistence(timeout: 8))
        if !liquidation.isHittable {
            reveal(liquidation, in: app)
        }
        attachScreenshot("binance-position-expanded-light-xl")
    }

    @MainActor
    func testManualCloseTwoStep() {
        let app = launchTool("binance", .light, .standard)
        let card = app.descendants(matching: .any)["binance.position.QQQUSDT-long"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        let manual = app.descendants(matching: .any)["binance.position.QQQUSDT-long.manualClose"]
        reveal(manual, in: app)
        tapWhenSettled(manual)
        XCTAssertTrue(app.staticTexts["只挂 Maker 限价单，不会立即成交。"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.descendants(matching: .any)["binance.manualClose.last"].label, "505.00")
        XCTAssertEqual(app.textFields["binance.manualClose.price"].value as? String, "506.51")
        XCTAssertFalse(app.staticTexts["标记价"].exists)
        attachScreenshot("binance-manual-close-light-standard")
        tapWhenSettled(app.buttons["挂单平仓"])
        let confirm = app.buttons["确认挂单平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出平仓委托", in: app))
    }

    @MainActor
    func testModifyOrderPrice() {
        let app = launchTool("binance", .light, .standard)
        selectOrders(app)
        let price = app.descendants(matching: .any)["binance.order.o123456.editPrice"]
        reveal(price, in: app)
        tapWhenSettled(price)
        XCTAssertTrue(app.navigationBars["修改委托价格"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.descendants(matching: .any)["binance.modify.last"].label, "505.00")
        attachScreenshot("binance-modify-order-light-standard")
        tapWhenSettled(app.buttons["保存修改"])
        XCTAssertTrue(waitForToast("success", containing: "已修改委托", in: app))
    }

    @MainActor
    func testModifyCloseOrderPriceFromPosition() {
        let app = launchTool("binance", .light, .standard)
        let toggle = app.descendants(matching: .any)["binance.position.QQQUSDT-long.details.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        let price = app.descendants(matching: .any)["binance.position.QQQUSDT-long.orderPrice"]
        reveal(price, in: app)
        tapWhenSettled(price)
        XCTAssertTrue(app.navigationBars["修改委托价格"].waitForExistence(timeout: 8))
        tapWhenSettled(app.buttons["保存修改"])
        XCTAssertTrue(waitForToast("success", containing: "已修改委托", in: app))
    }

    @MainActor
    func testOrdersAccessibilityXL() {
        let app = launchTool("binance", .light, .xl)
        let menu = app.descendants(matching: .any)["binance.tab.menu"]
        reveal(menu, in: app)
        tapWhenSettled(menu)
        tapWhenSettled(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "当前委托")).firstMatch)
        let cancel = app.buttons["撤单"].firstMatch
        reveal(cancel, in: app)
        attachScreenshot("binance-orders-light-xl")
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
