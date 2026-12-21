import XCTest

/// 币安界面测试（收益统计）：夹具回放（`Fixtures/binance/state.json` 的统计），不连真实服务器，更不会下单。
/// 默认夹具：起始资金 1,000，现在 1,250.50。
/// `flat` 是账本还没开始记账（只有一句话），`cloud-unreachable` 是云服务连不上（统计不依赖它），
/// `not-configured` 是云服务没配置（统计没有）。
final class BinanceStatsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testStatsShowTheFourPeriods() {
        let app = launch(.light, .standard)
        let capital = item("binance.stats.capital", in: app)
        // 滚到最后一块统计露出来为止：「收益」整张卡（标题、资金、四块）才都在屏幕里。
        reveal(item("binance.stats.tile.total", in: app), in: app)
        XCTAssertEqual(capital.label, "当前资金 1,250.50 美元，起始 1,000.00 美元")
        let tiles = [
            "today": "今日，收益率 +1.00%，+12.34 美元", "month": "本月，收益率 -2.36%，-30.20 美元",
            "year": "本年，收益率 +25.05%，+250.50 美元", "total": "累计，收益率 +25.05%，+250.50 美元",
        ]
        for (key, label) in tiles {
            let tile = item("binance.stats.tile.\(key)", in: app)
            XCTAssertTrue(tile.exists, key)
            XCTAssertEqual(tile.label, label, key)
        }
        XCTAssertFalse(item("binance.stats.pending", in: app).exists, "有统计就没有「还在准备」那句话")
        XCTAssertFalse(item("binance.calendar.title", in: app).exists, "页面上没有历史板块")
        attachScreenshot("binance-stats-light-standard")
    }

    @MainActor
    func testANewLedgerOnlyHasThePendingSentence() {
        let app = launch(.light, .standard, scenario: "flat")
        let pending = item("binance.stats.pending", in: app)
        reveal(pending, in: app)
        XCTAssertEqual(pending.label, "收益统计还在准备：OneBox 读到第一批收入流水之后就会显示。")
        for id in ["binance.stats.capital", "binance.stats.tile.today"] {
            XCTAssertFalse(item(id, in: app).exists, "没开始记账时不画零：\(id)")
        }
    }

    @MainActor
    func testStatsDoNotNeedTheCloudService() {
        let app = launch(.light, .standard, scenario: "cloud-unreachable")
        let capital = item("binance.stats.capital", in: app)
        reveal(capital, in: app)
        XCTAssertTrue(capital.exists)
    }

    @MainActor
    func testAnUnconfiguredCloudServiceShowsPendingStats() {
        let app = launch(.light, .standard, scenario: "not-configured")
        let pending = item("binance.stats.pending", in: app)
        reveal(pending, in: app)
        XCTAssertTrue(pending.exists, "没配置云服务就没有收益统计")
    }

    @MainActor
    func testStatsInDark() {
        let app = launch(.dark, .standard)
        reveal(item("binance.stats.tile.total", in: app), in: app)
        attachScreenshot("binance-stats-dark-standard")
    }

    @MainActor
    func testStatsWithLargeText() {
        let app = launch(.light, .xl)
        let capital = item("binance.stats.capital", in: app)
        reveal(capital, in: app)
        attachScreenshot("binance-stats-light-xl")
        for key in ["today", "month", "year", "total"] {
            XCTAssertTrue(item("binance.stats.tile.\(key)", in: app).exists, key)
        }
        reveal(item("binance.stats.tile.total", in: app), in: app)
        attachScreenshot("binance-stats-light-xl-tiles")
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

    /// reveal 滑动页面，直到元素点得到：元素在屏幕上半以上就往下拉，否则往上推。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 14) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable {
            scrollPage(app, towardsTop: element.frame.midY < app.frame.midY)
        }
    }

    /// scrollPage 在屏幕最左边的空白处拖一段：从屏幕中间起拖可能落在可点的卡片与按钮上，页面纹丝不动。
    @MainActor
    private func scrollPage(_ app: XCUIApplication, towardsTop: Bool) {
        let from = CGVector(dx: 0.02, dy: towardsTop ? 0.3 : 0.8)
        let to = CGVector(dx: 0.02, dy: towardsTop ? 0.8 : 0.3)
        app.coordinate(withNormalizedOffset: from).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to))
    }
}
