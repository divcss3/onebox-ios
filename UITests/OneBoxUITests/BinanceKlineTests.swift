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
        let initial = chart.value as? String ?? ""
        XCTAssertFalse(initial.contains("水平线"), "没长按之前不显示十字线")

        // 点一下不再选一根，也不会出十字线。
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45)).tap()
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertFalse((chart.value as? String ?? "").contains("水平线"), "点一下不触发十字线")

        // 长按原地触发十字线：竖线落在手指那一格，水平线在手指的高度。
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45)).press(forDuration: 0.6)
        let pressed = chart.value as? String ?? ""
        XCTAssertTrue(pressed.contains("水平线"), "长按后要出现水平线与价格：\(pressed)")
        let pressedPrice = crosshairPrice(pressed)
        XCTAssertFalse(pressedPrice.isEmpty, "长按后要读出水平线价格：\(pressed)")
        attachScreenshot("binance-kline-crosshair-left-card-light-standard")

        // 手指离开 1 秒后隐藏，读屏读数回到最新一根。
        waitUntil(chart, "NOT (value CONTAINS '水平线')", "手指离开 1 秒后十字线要隐藏", timeout: 5)
        let hidden = chart.value as? String ?? ""
        XCTAssertEqual(readoutBar(hidden), readoutBar(initial), "隐藏后读屏读数回到最新一根")

        // 再长按并拖动：横竖都跟手，选中的 K 线与水平线价格都换。
        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.45))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.72))
        start.press(forDuration: 0.6, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
        let dragged = chart.value as? String ?? ""
        XCTAssertTrue(dragged.contains("水平线"), "长按拖动时十字线跟手：\(dragged)")
        XCTAssertNotEqual(readoutBar(dragged), readoutBar(initial), "横向跟手后选中的 K 线要换一根")
        XCTAssertNotEqual(crosshairPrice(dragged), pressedPrice, "纵向跟手后水平线价格要跟着变")
        attachScreenshot("binance-kline-crosshair-light-standard")

        // 等它隐藏后，横向拖动才可以往回翻图。
        waitUntil(chart, "NOT (value CONTAINS '水平线')", "松手 1 秒后十字线隐藏", timeout: 5)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        let panned = chart.value as? String ?? ""
        XCTAssertNotEqual(panned, hidden, "隐藏之后横向拖动才能往回翻，图上的时间范围会换")
        XCTAssertFalse(app.buttons["binance.chart.latest"].exists, "没有单独的回到最新按钮")
        attachScreenshot("binance-kline-panned-light-standard")
    }

    @MainActor
    func testDraggingChartDownDismissesOrderSheet() {
        let app = launchTool("binance", .light)
        openBtcOrder(app)
        let chart = app.descendants(matching: .any)["binance.chart"]
        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(waitForDisappearance(of: chart), "从图上往下拖要能关掉下单弹层")
        XCTAssertTrue(waitForDisappearance(of: app.segmentedControls["binance.chart.interval"]))
    }

    /// readoutBar 从图的读屏值里取出那一根 K 线的读数（时间与开高低收），不含上一屏范围与水平线价格。
    private func readoutBar(_ value: String) -> String {
        value.split(separator: "；").map(String.init).first { $0.contains(" · 开 ") } ?? ""
    }

    /// crosshairPrice 从图的读屏值里取出水平线价格那一段。
    private func crosshairPrice(_ value: String) -> String {
        value.split(separator: "；").map(String.init).first { $0.hasPrefix("水平线 ") } ?? ""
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
