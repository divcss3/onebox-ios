import XCTest

final class BinancePairTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testAddPairFromNavigationBar() {
        let app = launchTool("binance", .light, .standard, scenario: "no-pairs")
        tapWhenSettled(app.descendants(matching: .any)["binance.add.pair"])
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.add"].waitForExistence(timeout: 8))
        let symbol = app.descendants(matching: .any)["binance.pair.editor.symbol"]
        XCTAssertTrue(symbol.waitForExistence(timeout: 8))
        tapWhenSettled(symbol)
        // 末尾的换行是键盘上的「完成」：收起键盘，提交按钮才不会被盖住。
        symbol.typeText("ETHUSDT\n")
        let submit = app.descendants(matching: .any)["binance.pair.editor.submit"]
        reveal(submit, in: app)
        tapWhenSettled(submit)
        XCTAssertTrue(waitForToast("success", containing: "已添加交易对", in: app))
    }

    @MainActor
    func testEditPairSheetLight() {
        let app = launchTool("binance", .light, .standard)
        tapPencil(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-light-standard")
    }

    @MainActor
    func testEditPairSheetDark() {
        let app = launchTool("binance", .dark, .standard)
        tapPencil(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-dark-standard")
    }

    @MainActor
    func testEditPairSheetAccessibilityXL() {
        let app = launchTool("binance", .light, .xl)
        tapPencil(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-light-xl")
    }

    @MainActor
    func testEditPairFromPencil() {
        let app = launchTool("binance", .light, .standard)
        tapPencil(app, "QQQUSDT")
        let qty = app.descendants(matching: .any)["binance.pair.editor.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.editor.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
    }

    @MainActor
    func testDeletePair() {
        let app = launchTool("binance", .light, .standard)
        tapPencil(app, "SOLUSDT")
        tapWhenSettled(app.buttons[BinanceFixtureMessages.deletePair])
        tapWhenSettled(app.buttons[BinanceFixtureMessages.confirmDelete])
        XCTAssertTrue(waitForToast("success", containing: "已删除交易对", in: app))
    }

    /// tapPencil 等页面停稳（铅笔的位置连续一秒多没有动）再点它：刚启动时数据与布局还在陆续到位，
    /// 点得太早会落在挪动之前的位置上。
    @MainActor
    private func tapPencil(_ app: XCUIApplication, _ symbol: String) {
        let pencil = app.descendants(matching: .any)["binance.pair.\(symbol).edit"]
        XCTAssertTrue(pencil.waitForExistence(timeout: 10), "要点的铅笔得先出现：\(symbol)")
        var last = pencil.frame
        var steady = 0
        for _ in 0..<40 {
            Thread.sleep(forTimeInterval: 0.15)
            let now = pencil.frame
            steady = now == last ? steady + 1 : 0
            last = now
            if steady >= 8 { break }
        }
        tapWhenSettled(pencil)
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

/// BinanceFixtureMessages 是界面测试里要点的固定文案，与 ToolBinance 的 `BinanceMessages` 逐字一致。
private enum BinanceFixtureMessages {
    static let deletePair = "删除交易对"
    static let confirmDelete = "确认删除"
}
