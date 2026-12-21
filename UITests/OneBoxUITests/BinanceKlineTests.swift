import XCTest

final class BinanceKlineTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testChartOpensFromPairSheet() {
        let app = launchTool("binance", .light, .standard)
        openBtcOrder(app)
        attachScreenshot("binance-kline-light-standard")
    }

    @MainActor
    func testChartDark() {
        let app = launchTool("binance", .dark, .standard)
        openBtcOrder(app)
        attachScreenshot("binance-kline-dark-standard")
    }

    @MainActor
    func testChartAccessibilityXL() {
        let app = launchTool("binance", .light, .xl)
        openBtcOrder(app)
        attachScreenshot("binance-kline-light-xl")
    }

    @MainActor
    private func openBtcOrder(_ app: XCUIApplication) {
        _ = revealPair("BTCUSDT", in: app)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.BTCUSDT.price"])
        XCTAssertTrue(app.descendants(matching: .any)["binance.chart.interval"].waitForExistence(timeout: 10))
        let ema5 = app.descendants(matching: .any)["binance.chart.ema.5"]
        XCTAssertTrue(ema5.waitForExistence(timeout: 20))
        if let value = ema5.value as? String, let price = Double(value) {
            XCTAssertGreaterThan(price, 90_000, "BTC 夹具 K 线应与行情同量级")
        }
    }

    @MainActor
    func testCrossToggle() {
        let app = launchTool("binance", .light, .standard)
        _ = revealPair("BTCUSDT", in: app)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.BTCUSDT.price"])
        let toggle = app.switches["binance.cross.switch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }
}
