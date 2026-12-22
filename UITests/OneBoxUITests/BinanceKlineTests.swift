import XCTest

final class BinanceKlineTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testChartOpensFromPairSheet() {
        let app = launchTool("binance", .light)
        openBtcOrder(app)
        attachScreenshot("binance-kline-light-standard")
    }

    @MainActor
    func testChartFourHourLight() {
        let app = launchTool("binance", .light)
        openBtcOrder(app)
        let interval = app.segmentedControls["binance.chart.interval"]
        XCTAssertTrue(interval.waitForExistence(timeout: 8))
        tapWhenSettled(interval.buttons["4小时"])
        let chart = app.descendants(matching: .any)["binance.chart"]
        waitUntil(
            chart, "value CONTAINS '11-28 20:00'", "切成 4 小时之后要读到这个周期的 K 线", timeout: 10)
        attachScreenshot("binance-kline-4h-light-standard")
    }

    @MainActor
    func testChartDark() {
        let app = launchTool("binance", .dark)
        openBtcOrder(app)
        attachScreenshot("binance-kline-dark-standard")
    }

    @MainActor
    private func openBtcOrder(_ app: XCUIApplication) {
        _ = revealPair("BTCUSDT", in: app)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.BTCUSDT.price"])
        XCTAssertTrue(app.descendants(matching: .any)["binance.chart.interval"].waitForExistence(timeout: 10))
        let chart = app.descendants(matching: .any)["binance.chart"]
        XCTAssertTrue(chart.waitForExistence(timeout: 20))
        let value = chart.value as? String ?? ""
        guard let range = value.range(of: "开 ") else {
            XCTFail("K 线的无障碍值要带最新一根的开高低收：\(value)")
            return
        }
        let number = value[range.upperBound...].prefix { $0.isNumber || $0 == "." }
        XCTAssertGreaterThan(Double(number) ?? 0, 90_000, "BTC 夹具 K 线应与行情同量级")
    }

    @MainActor
    func testCrosshairShowsTimeAndPrice() {
        let app = launchTool("binance", .light)
        openBtcOrder(app)
        let chart = app.descendants(matching: .any)["binance.chart"]

        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45)).tap()
        waitUntil(chart, "value CONTAINS '水平线'", "点中蜡烛后图上要有水平线与价格", timeout: 5)
        let tapped = chart.value as? String ?? ""
        attachScreenshot("binance-kline-crosshair-light-standard")

        let moved = expectation(
            for: NSPredicate(format: "value != %@", tapped), evaluatedWith: chart)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45))
            .press(
                forDuration: 0.1,
                thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.75)))
        XCTAssertEqual(
            XCTWaiter().wait(for: [moved], timeout: 5), .completed, "上下拖动后水平线的价格要跟着变")
        attachScreenshot("binance-kline-crosshair-dragged-light-standard")
    }

    @MainActor
    func testCrossToggle() {
        let app = launchTool("binance", .light)
        _ = revealPair("BTCUSDT", in: app)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.BTCUSDT.price"])
        let toggle = app.switches["binance.cross.switch"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }
}
