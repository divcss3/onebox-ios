import XCTest

final class BinancePairTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testAddPairFromNavigationBar() {
        let app = launchTool("binance", appearance: .light, textSize: .standard, scenario: "no-pairs")
        tapWhenSettled(app.descendants(matching: .any)["binance.add.pair"])
        let symbol = app.descendants(matching: .any)["binance.pair.editor.symbol"]
        XCTAssertTrue(symbol.waitForExistence(timeout: 8))
        tapWhenSettled(symbol)
        symbol.typeText("ETHUSDT")
        tapWhenSettled(app.buttons[BinanceFixtureMessages.add])
        XCTAssertTrue(waitForToast("success", containing: "已添加交易对", in: app))
    }

    @MainActor
    func testEditPairFromPencil() {
        let app = launchTool("binance", appearance: .light, textSize: .standard)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.QQQUSDT.edit"])
        let qty = app.descendants(matching: .any)["binance.pair.editor.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(app.buttons[BinanceFixtureMessages.savePair])
        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
    }

    @MainActor
    func testDeletePair() {
        let app = launchTool("binance", appearance: .light, textSize: .standard)
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.SOLUSDT.edit"])
        tapWhenSettled(app.buttons[BinanceFixtureMessages.deletePair])
        tapWhenSettled(app.buttons[BinanceFixtureMessages.confirmDelete])
        XCTAssertTrue(waitForToast("success", containing: "已删除交易对", in: app))
    }
}

/// BinanceFixtureMessages 是界面测试里要点的固定文案，与 ToolBinance 的 `BinanceMessages` 逐字一致。
private enum BinanceFixtureMessages {
    static let add = "添加"
    static let savePair = "保存修改"
    static let deletePair = "删除交易对"
    static let confirmDelete = "确认删除"
}
