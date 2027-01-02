import XCTest

final class BinanceTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testDefaultLight() {
        let app = launch(.light)
        let card = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertTrue(item("binance.pairs.card", in: app).exists, "交易对表格在同一张卡片里")
        XCTAssertGreaterThan(card.frame.width, card.frame.height * 2, "交易对占整行宽")
        let chart = item("binance.pair.QQQUSDT.offset", in: app)
        XCTAssertEqual(chart.frame.width, 144, accuracy: 1, "走势小图固定长度并居中")
        XCTAssertEqual(chart.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(item("binance.pair.QQQUSDT.symbol", in: app).label, "QQQ")
        XCTAssertEqual(item("binance.pair.QQQUSDT.session", in: app).label, "盘中")
        XCTAssertFalse(item("binance.pair.BTCUSDT.session", in: app).exists)
        XCTAssertEqual(item("binance.pair.QQQUSDT.price", in: app).label, "505.00")
        XCTAssertEqual(item("binance.pair.QQQUSDT.offset", in: app).label, "平仓偏移 ±1.50")
        XCTAssertTrue(item("binance.balance.total", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.balance.total", in: app).label, "$125.50")
        XCTAssertTrue(app.segmentedControls["binance.tab"].buttons["持有仓位 2"].exists)
        XCTAssertTrue(item("binance.position.QQQUSDT-long", in: app).exists)
        XCTAssertEqual(item("binance.position.QQQUSDT-long.fundingFee", in: app).label, "资金费 -$0.51")
        XCTAssertFalse(item("binance.position.ANTUSDT-short.fundingFee", in: app).exists)
        XCTAssertEqual(item("binance.positions.totalPnl", in: app).label, "浮盈 +$49.60")
        attachScreenshot("binance-default-light-standard")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark)
        XCTAssertTrue(item("binance.pair.BTCUSDT", in: app).waitForExistence(timeout: 12))
        attachScreenshot("binance-default-dark-standard")
    }

    @MainActor
    func testUnderlyingClosedLight() {
        let app = launch(.light, scenario: "underlying-closed")
        let card = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.pair.QQQUSDT.session", in: app).label, "休市")
        XCTAssertEqual(item("binance.pair.QQQUSDT.price", in: app).label, "505.00")
        XCTAssertTrue(item("binance.pair.QQQUSDT.offset", in: app).exists)
        attachScreenshot("binance-underlying-closed-light-standard")
    }

    @MainActor
    func testUnderlyingClosedDark() {
        let app = launch(.dark, scenario: "underlying-closed")
        let card = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.pair.QQQUSDT.session", in: app).label, "休市")
        XCTAssertEqual(item("binance.pair.QQQUSDT.price", in: app).label, "505.00")
        attachScreenshot("binance-underlying-closed-dark-standard")
    }

    @MainActor
    func testASharePreOpenLight() {
        let app = launch(.light, scenario: "ashare-preopen")
        let card = item("binance.pair.CXMTUSDT", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertEqual(item("binance.pair.CXMTUSDT.session", in: app).label, "盘前")
        XCTAssertEqual(item("binance.pair.QQQUSDT.session", in: app).label, "盘中")
        attachScreenshot("binance-ashare-preopen-light-standard")
    }

    @MainActor
    func testStaleDisablesOrderButtons() {
        let app = launch(.light, scenario: "stale")
        XCTAssertTrue(item("binance.pair.QQQUSDT.price", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(item("binance.pair.QQQUSDT.price", in: app))
        XCTAssertTrue(item("binance.order.buy", in: app).waitForExistence(timeout: 8))
        XCTAssertFalse(item("binance.order.buy", in: app).isEnabled)
    }

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("binance", appearance, scenario: scenario)
    }

    @MainActor
    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }
}
