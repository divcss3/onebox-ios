import XCTest

final class BinanceTradeTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testBuyLongTwoStep() {
        let app = launchTool("binance", appearance: .light, textSize: .standard, scenario: "flat")
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.order"])
        let buy = app.buttons["买入做多 (Maker)"]
        XCTAssertTrue(buy.waitForExistence(timeout: 8))
        tapWhenSettled(buy)
        let confirm = app.buttons["确认买入做多"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出买入做多委托", in: app))
    }

    @MainActor
    func testClosePositionTwoStep() {
        let app = launchTool("binance", appearance: .light, textSize: .standard)
        let close = app.buttons["一键平仓"]
        XCTAssertTrue(close.waitForExistence(timeout: 12))
        tapWhenSettled(close)
        let confirm = app.buttons["确认平仓"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 2))
        tapWhenSettled(confirm)
        XCTAssertTrue(waitForToast("success", containing: "已挂出平仓委托", in: app))
    }

    @MainActor
    func testCancelOrder() {
        let app = launchTool("binance", appearance: .light, textSize: .standard)
        tapWhenSettled(app.descendants(matching: .any)["binance.tab.orders"])
        let cancel = app.buttons["撤单"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        tapWhenSettled(cancel)
        XCTAssertTrue(waitForToast("success", containing: "已撤销委托", in: app))
    }
}
