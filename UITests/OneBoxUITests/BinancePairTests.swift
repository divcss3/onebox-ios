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
        tapPairToEdit(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-light-standard")
    }

    @MainActor
    func testEditPairSheetDark() {
        let app = launchTool("binance", .dark)
        tapPairToEdit(app, "QQQUSDT")
        XCTAssertTrue(app.descendants(matching: .any)["binance.pair.editor.sheet.edit"].waitForExistence(timeout: 8))
        attachScreenshot("binance-pair-editor-dark-standard")
    }

    @MainActor
    func testPairsStackVerticallyInOneCard() {
        let app = launchTool("binance", .light)
        let card = item("binance.pairs.card", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12), "交易对放在同一张卡里")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        let ant = item("binance.pair.ANTUSDT", in: app)
        let btc = item("binance.pair.BTCUSDT", in: app)
        let sol = item("binance.pair.SOLUSDT", in: app)
        XCTAssertTrue(ant.exists)
        XCTAssertTrue(btc.exists)
        XCTAssertTrue(sol.exists)
        XCTAssertEqual(qqq.frame.midX, ant.frame.midX, accuracy: 2, "交易对竖着排一列")
        XCTAssertEqual(ant.frame.midX, btc.frame.midX, accuracy: 2)
        XCTAssertEqual(btc.frame.midX, sol.frame.midX, accuracy: 2)
        XCTAssertLessThan(qqq.frame.midY, ant.frame.midY, "QQQ 在 ANT 上面")
        XCTAssertLessThan(ant.frame.midY, btc.frame.midY, "ANT 在 BTC 上面")
        XCTAssertLessThan(btc.frame.midY, sol.frame.midY, "BTC 在 SOL 上面")
        XCTAssertGreaterThan(qqq.frame.width, app.frame.width * 0.7, "每行占满卡片宽度")
        let qqqPrice = item("binance.pair.QQQUSDT.price", in: app)
        let antPrice = item("binance.pair.ANTUSDT.price", in: app)
        XCTAssertEqual(qqqPrice.frame.maxX, antPrice.frame.maxX, accuracy: 2, "价格靠右对齐")
        let qqqSymbol = item("binance.pair.QQQUSDT.symbol", in: app)
        let antSymbol = item("binance.pair.ANTUSDT.symbol", in: app)
        XCTAssertEqual(qqqSymbol.frame.minX, antSymbol.frame.minX, accuracy: 2, "左侧币种靠左对齐")
        let chart = item("binance.pair.QQQUSDT.offset", in: app)
        XCTAssertEqual(chart.frame.width, 144, accuracy: 1, "走势小图固定长度")
        XCTAssertEqual(chart.frame.midX, app.frame.midX, accuracy: 2, "走势小图在行里居中")
        let btcChart = item("binance.pair.BTCUSDT.offset", in: app)
        XCTAssertEqual(btcChart.frame.width, chart.frame.width, accuracy: 1, "各行小图长度一致")
        XCTAssertEqual(btcChart.frame.midX, chart.frame.midX, accuracy: 1, "各行小图居中对齐")
        XCTAssertFalse(item("binance.pairs.toggle", in: app).exists, "四个交易对不需要展开")
        attachScreenshot("binance-pairs-light-standard")
    }

    @MainActor
    func testCollapsedPairsExpandAndCollapse() {
        let app = launchTool("binance", .light, scenario: "pairs-extra")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        let sol = item("binance.pair.SOLUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        XCTAssertTrue(sol.exists)
        XCTAssertFalse(item("binance.pair.ETHUSDT", in: app).exists, "折叠时不显示第五个标的")
        let toggle = item("binance.pairs.toggle", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 8))
        XCTAssertEqual(toggle.label, "展开其余 1 个标的")
        tapWhenSettled(toggle)
        let eth = item("binance.pair.ETHUSDT", in: app)
        XCTAssertTrue(eth.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(eth.frame.midY, sol.frame.midY, "展开后其余标的接在后面")
        XCTAssertEqual(item("binance.pairs.toggle", in: app).label, "收起")
        attachScreenshot("binance-pairs-expanded-light-standard")
        tapWhenSettled(item("binance.pairs.toggle", in: app))
        XCTAssertTrue(waitForDisappearance(of: eth))
    }

    /// 在交易对列表上向上滑动要能滚动整个页面：列表行的长按手势在成立前必须失败，不能截走滚动。
    @MainActor
    func testSwipingOnPairListScrollsPage() {
        // 多一个折叠的标的，页面才有足够长的滚动余量：默认四个标的与两张持仓卡几乎正好一屏。
        let app = launchTool("binance", .light, scenario: "pairs-extra")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        XCTAssertTrue(item("binance.pairs.toggle", in: app).waitForExistence(timeout: 8))
        let card = item("binance.pairs.card", in: app)
        let before = card.frame.minY
        // 起止点按屏幕坐标定死：目标点若跟着滚动中的卡片走，拖到一半坐标就会挪位。
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(
            CGVector(dx: card.frame.midX, dy: card.frame.minY + card.frame.height * 0.85))
        let end = origin.withOffset(
            CGVector(dx: card.frame.midX, dy: card.frame.minY + card.frame.height * 0.15))
        start.press(forDuration: 0.05, thenDragTo: end)
        let deadline = Date().addingTimeInterval(5)
        var moved = false
        while Date() < deadline {
            if card.frame.minY < before - 40 {
                moved = true
                break
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(moved, "在交易对列表上滑动要能滚动页面（前 \(before)，现在 \(card.frame.minY)）")
        XCTAssertFalse(item("binance.pair.editor.sheet.edit", in: app).exists, "滑动不打开编辑弹层")
    }

    @MainActor
    func testDraggingReordersPairs() {
        // 保存请求停在半路，乐观顺序不会被下一轮静态夹具的 GET /state 冲回去。
        let app = launchTool("binance", .light, scenario: "sort-saving")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        let ant = item("binance.pair.ANTUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        XCTAssertTrue(ant.exists)
        dragRow("QQQUSDT", below: "ANTUSDT", in: app)
        let deadline = Date().addingTimeInterval(5)
        var moved = false
        while Date() < deadline {
            if item("binance.pair.ANTUSDT", in: app).frame.midY
                < item("binance.pair.QQQUSDT", in: app).frame.midY
            {
                moved = true
                break
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(moved, "长按直接拖动后 ANT 排到 QQQ 前面")
        XCTAssertFalse(item("binance.order.buy", in: app).exists, "拖动排序不打开下单弹层")
        attachScreenshot("binance-pair-drag-sorted-light-standard")
    }

    @MainActor
    func testPairSortErrorStaysInTheCard() {
        let app = launchTool("binance", .light, scenario: "sort-error")
        let qqq = item("binance.pair.QQQUSDT", in: app)
        XCTAssertTrue(qqq.waitForExistence(timeout: 12))
        dragRow("QQQUSDT", below: "ANTUSDT", in: app)
        let error = item("binance.pair.sort.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        XCTAssertEqual(error.label, "交易对列表已经变化，请刷新后再排序")
    }

    /// dragRow 从一行的左侧按住 0.7 秒再慢慢拖到下一行偏下的位置，停一下才松手。
    @MainActor
    private func dragRow(_ fromSymbol: String, below toSymbol: String, in app: XCUIApplication) {
        let first = item("binance.pair.\(fromSymbol)", in: app)
        let second = item("binance.pair.\(toSymbol)", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        XCTAssertTrue(second.exists)
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.5))
        let end = second.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.85))
        start.press(forDuration: 0.7, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    @MainActor
    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    @MainActor
    func testTapChartOpensOrderSheet() {
        let app = launchTool("binance", .light)
        let chart = item("binance.pair.QQQUSDT.offset", in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 12))
        tapWhenSettled(chart)
        XCTAssertTrue(app.textFields["binance.order.qty"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["买入做多 (Maker)"].exists)
    }

    @MainActor
    func testTapSessionTagOpensEditor() {
        let app = launchTool("binance", .light)
        let tag = item("binance.pair.QQQUSDT.session", in: app)
        XCTAssertTrue(tag.waitForExistence(timeout: 12))
        tapWhenSettled(tag)
        XCTAssertTrue(item("binance.pair.editor.sheet.edit", in: app).waitForExistence(timeout: 8))
    }

    @MainActor
    func testEditPairFromCard() {
        let app = launchTool("binance", .light)
        tapPairToEdit(app, "QQQUSDT")
        let qty = app.descendants(matching: .any)["binance.pair.editor.qty"]
        XCTAssertTrue(qty.waitForExistence(timeout: 8))
        tapWhenSettled(app.descendants(matching: .any)["binance.pair.editor.submit"])
        XCTAssertTrue(waitForToast("success", containing: "已保存", in: app))
    }

    @MainActor
    func testDeletePair() {
        let app = launchTool("binance", .light)
        tapPairToEdit(app, "SOLUSDT")
        tapWhenSettled(app.buttons[BinanceFixtureMessages.deletePair])
        tapWhenSettled(app.buttons[BinanceFixtureMessages.confirmDelete])
        XCTAssertTrue(waitForToast("success", containing: "已删除交易对", in: app))
    }

    /// tapPairToEdit 等页面停稳（交易对标题的位置连续一秒多没有动）再点它：刚启动时数据与布局还在陆续到位，
    /// 点得太早会落在挪动之前的位置上。
    @MainActor
    private func tapPairToEdit(_ app: XCUIApplication, _ symbol: String) {
        _ = revealPair(symbol, in: app)
        let title = app.descendants(matching: .any)["binance.pair.\(symbol).symbol"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "要点的交易对得先出现：\(symbol)")
        var last = title.frame
        var steady = 0
        for _ in 0..<40 {
            Thread.sleep(forTimeInterval: 0.15)
            let now = title.frame
            steady = now == last ? steady + 1 : 0
            last = now
            if steady >= 8 { break }
        }
        tapWhenSettled(title)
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
