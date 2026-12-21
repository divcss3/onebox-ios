import XCTest

final class BinanceTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("binance.pair.QQQUSDT", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.pair.QQQUSDT.symbol", in: app).label, "QQQ")
        XCTAssertEqual(item("binance.pair.QQQUSDT.session", in: app).label, "盘中")
        XCTAssertFalse(item("binance.pair.BTCUSDT.session", in: app).exists)
        XCTAssertEqual(item("binance.pair.QQQUSDT.price", in: app).label, "505.00")
        XCTAssertEqual(item("binance.pair.QQQUSDT.offset", in: app).label, "平仓偏移 ±1.50")
        XCTAssertTrue(item("binance.balance.total", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.balance.total", in: app).label, "125.50 USDT")
        XCTAssertTrue(app.segmentedControls["binance.tab"].buttons["持有仓位 2"].exists)
        XCTAssertTrue(item("binance.position.QQQUSDT-long", in: app).exists)
        attachScreenshot("binance-default-light-standard")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("binance.pair.BTCUSDT", in: app).waitForExistence(timeout: 12))
        attachScreenshot("binance-default-dark-standard")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("binance.pair.QQQUSDT", in: app).waitForExistence(timeout: 12))
        attachScreenshot("binance-default-light-xl")
        app.swipeUp()
        attachScreenshot("binance-default-light-xl-scrolled")
    }

    @MainActor
    func testStaleDisablesOrderButtons() {
        let app = launch(.light, .standard, scenario: "stale")
        XCTAssertTrue(item("binance.pair.QQQUSDT.price", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(item("binance.pair.QQQUSDT.price", in: app))
        XCTAssertTrue(item("binance.order.buy", in: app).waitForExistence(timeout: 8))
        XCTAssertFalse(item("binance.order.buy", in: app).isEnabled)
    }

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ text: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("binance", appearance, text, scenario: scenario)
    }

    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }
}
