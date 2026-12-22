import XCTest

final class BinancePairTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testAddPairFromNavigationBar() {
        let app = launchTool("binance", .light, scenario: "no-pairs")
        tapWhenSettled(app.descendants(matching: .any)["binance.add.pair"])
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.add"].waitForExistence(timeout: 8))
        let symbol = app.descendants(matching: .any)["binance.pair.editor.symbol"]
        XCTAssertTrue(symbol.waitForExistence(timeout: 8))
        tapWhenSettled(symbol)
        // 末尾的换行是键盘上的「完成」：收起键盘，提交按钮才不会被盖住。
        symbol.typeText("ETH\n")
        let submit = app.descendants(matching: .any)["binance.pair.editor.submit"]
        reveal(submit, in: app)
        tapWhenSettled(submit)
        XCTAssertTrue(waitForToast("success", containing: "已添加交易对", in: app))
    }

    @MainActor
    func testEditPairSheetLight() {
        let app = launchTool("binance", .light)
        tapPencil(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-light-standard")
    }

    @MainActor
    func testEditPairSheetDark() {
        let app = launchTool("binance", .dark)
        tapPencil(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-dark-standard")
    }

    @MainActor
    func testPairsSitInATwoByTwoGridPage() {
        let app = launchTool("binance", .light)
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        let ant = item("binance.pair.ANTUSDT", in: app)
        let btc = item("binance.pair.BTCUSDT", in: app)
        let sol = item("binance.pair.SOLUSDT", in: app)
        XCTAssertTrue(ant.exists)
        XCTAssertTrue(btc.exists)
        XCTAssertTrue(sol.exists)
        XCTAssertEqual(qqq.frame.midY, ant.frame.midY, accuracy: 2, "第一行两张卡片")
        XCTAssertLessThan(qqq.frame.maxX, ant.frame.minX, "卡片并排、不重叠")
        XCTAssertEqual(btc.frame.midY, sol.frame.midY, accuracy: 2, "第二行两张卡片")
        XCTAssertLessThan(btc.frame.maxX, sol.frame.minX, "第二行并排、不重叠")
        XCTAssertGreaterThan(btc.frame.minY, qqq.frame.maxY, "第二行在第一行下方")
        XCTAssertGreaterThan(qqq.frame.width, app.frame.width / 3, "田字格每张卡片约占半屏宽")
        attachScreenshot("binance-pairs-light-standard")
    }

    @MainActor
    func testLongPressOpensPairSortSheet() {
        let app = launchTool("binance", .light)
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        qqq.press(forDuration: 0.8)
        let sheet = item("binance.pair.sort.sheet", in: app)
        XCTAssertTrue(sheet.waitForExistence(timeout: 8))
        XCTAssertEqual(item("binance.pair.sort.QQQUSDT", in: app).label, "QQQ")
        XCTAssertEqual(item("binance.pair.sort.ANTUSDT", in: app).label, "ANT")
        XCTAssertFalse(item("binance.order.buy", in: app).exists, "长按不打开下单弹层")
        attachScreenshot("binance-pair-sort-light-standard")
    }

    @MainActor
    func testPairSortSheetDark() {
        let app = launchTool("binance", .dark)
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        qqq.press(forDuration: 0.8)
        XCTAssertTrue(item("binance.pair.sort.sheet", in: app).waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-sort-dark-standard")
    }

    @MainActor
    func testDraggingInPairSortSheetMovesTheRow() {
        // 保存请求停在半路，乐观顺序不会被下一轮静态夹具的 GET /state 冲回去。
        let app = launchTool("binance", .light, scenario: "sort-saving")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        qqq.press(forDuration: 0.8)
        XCTAssertTrue(item("binance.pair.sort.sheet", in: app).waitForExistence(timeout: 8))
        dragSortRow("QQQUSDT", below: "ANTUSDT", in: app)
        let deadline = Date().addingTimeInterval(5)
        var moved = false
        while Date() < deadline {
            if item("binance.pair.sort.ANTUSDT", in: app).frame.minY
                < item("binance.pair.sort.QQQUSDT", in: app).frame.minY
            {
                moved = true
                break
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(moved, "拖动右侧手柄后 ANT 排到 QQQ 前面")
    }

    @MainActor
    func testPairSortErrorStaysInTheSheet() {
        let app = launchTool("binance", .light, scenario: "sort-error")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        qqq.press(forDuration: 0.8)
        XCTAssertTrue(item("binance.pair.sort.sheet", in: app).waitForExistence(timeout: 8))
        dragSortRow("QQQUSDT", below: "ANTUSDT", in: app)
        let error = item("binance.pair.sort.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        XCTAssertEqual(error.label, "交易对列表已经变化，请刷新后再排序")
    }

    /// dragSortRow 从行的最右边（系统的拖动柄）按住，慢慢拖到下一行中间偏下再停一下。
    @MainActor
    private func dragSortRow(_ fromSymbol: String, below toSymbol: String, in app: XCUIApplication) {
        let first = item("binance.pair.sort.\(fromSymbol)", in: app)
        let second = item("binance.pair.sort.\(toSymbol)", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        XCTAssertTrue(second.exists)
        let cell = app.cells.containing(.staticText, identifier: "binance.pair.sort.\(fromSymbol)").firstMatch
        let handleX = cell.exists ? cell.frame.maxX - 32 : app.frame.maxX - 58
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: handleX, dy: first.frame.midY))
        let end = origin.withOffset(CGVector(dx: handleX, dy: second.frame.midY + 28))
        start.press(forDuration: 0.8, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    @MainActor
    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    @MainActor
    func testEditPairFromPencil() {
        let app = launchTool("binance", .light)
        tapPencil(app, "QQQUSDT")
        let qty = app.descendants(matching: .any)["binance.pair.editor.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.editor.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
    }

    @MainActor
    func testDeletePair() {
        let app = launchTool("binance", .light)
        tapPencil(app, "SOLUSDT")
        tapWhenSettled(app.buttons[BinanceFixtureMessages.deletePair])
        tapWhenSettled(app.buttons[BinanceFixtureMessages.confirmDelete])
        XCTAssertTrue(waitForToast("success", containing: "已删除交易对", in: app))
    }

    /// tapPencil 等页面停稳（铅笔的位置连续一秒多没有动）再点它：刚启动时数据与布局还在陆续到位，
    /// 点得太早会落在挪动之前的位置上。
    @MainActor
    private func tapPencil(_ app: XCUIApplication, _ symbol: String) {
        _ = revealPair(symbol, in: app)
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
