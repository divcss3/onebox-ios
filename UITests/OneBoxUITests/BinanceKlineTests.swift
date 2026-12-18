import XCTest

final class BinanceKlineTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testChartOpensFromPairSheet() {
        let app = launchTool("binance", appearance: .light, textSize: .standard)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.BTCUSDT.order"])
        XCTAssertTrue(app.descendants(matching: .any)["binance.chart.interval"].waitForExistence(timeout: 10))
        attachScreenshot("binance-kline-btcusdt")
    }

    @MainActor
    func testCrossToggle() {
        let app = launchTool("binance", appearance: .light, textSize: .standard)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.BTCUSDT.order"])
        let toggle = app.switches["binance.cross.switch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }
}
