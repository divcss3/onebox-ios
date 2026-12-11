import XCTest

/// 基金界面测试（纳指 ETF 对比）：夹具回放，不连真实服务器。
/// 夹具（`Fixtures/fund/etf.json`）是固定名单里的十二只基金，数字都是编的：博时含金量最高、华泰柏瑞溢价最低、
/// 嘉实与国泰费率并列最低；汇添富的年末净值日是 12-30、大成的最新净值日是 12-04，与整体（12-31、12-07）不一致。
/// `etf-partial` 里嘉实没有行情、国泰什么都没有、华夏没有费率、招商没有最新净值，并带两条告警；
/// `etf-failed` 是后端整块 502；`etf-empty` 是名单为空。
final class FundEtfTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// 含金量从高到低（默认排序）下十二只基金的顺序。
    private let byReal = [
        "513390", "513110", "159941", "513300", "159660", "513100", "513870", "159632", "159513", "159696", "159659",
        "159501",
    ]

    // MARK: 默认夹具

    @MainActor
    func testDefaultShowsTheWholeComparison() {
        let app = launch(.light, .standard)
        let meta = item("fund.etf.meta", in: app)
        reveal(meta, in: app)
        XCTAssertEqual(meta.label, "2025 年末起 · 净值 12-07 · 行情 12-08 15:00")
        XCTAssertEqual(item("fund.etf.winner.best_real", in: app).label, "含金量最高，博时，+7.98")
        XCTAssertEqual(item("fund.etf.winner.lowest_premium", in: app).label, "溢价最低，华泰柏瑞，+0.62%")
        XCTAssertEqual(item("fund.etf.winner.lowest_fee", in: app).label, "费率最低，嘉实、国泰，0.60%", "并列的都写上")
        XCTAssertFalse(item("fund.etf.notice", in: app).exists, "后端没有告警，就不说「部分数据暂未更新」")
        XCTAssertEqual(rowIDs(in: app), byReal, "默认按含金量从高到低")
        attachScreenshot("fund-etf-light-standard-top")

        let first = item("fund.etf.row.513390", in: app)
        XCTAssertEqual(
            first.label, "博时，513390.SH，第 1 名，含金量最高，含金量 +7.98，增长 +9.38%，溢价 +1.40%，费率 0.65%，1.9887 → 2.1752")
        let last = item("fund.etf.row.159501", in: app)
        XCTAssertEqual(
            last.label, "嘉实，159501.SZ，第 12 名，费率最低，含金量 -8.18，增长 +9.45%，溢价 +17.63%，费率 0.60%，1.6636 → 1.8208")
        reveal(item("fund.etf.row.159660", in: app), in: app)
        attachScreenshot("fund-etf-light-standard-rows")
        reveal(last, in: app)
        attachScreenshot("fund-etf-light-standard-bottom")
    }

    @MainActor
    func testEveryRowIsInTheAccessibilityTree() {
        let app = launch(.light, .standard)
        reveal(item("fund.etf.meta", in: app), in: app)
        XCTAssertEqual(rowIDs(in: app).count, 12, "十二只基金一只不少：不在屏幕上的行也要读得到")
    }

    @MainActor
    func testSortingReordersTheCards() {
        let app = launch(.light, .standard)
        let sort = item("fund.etf.sort", in: app)
        reveal(sort, in: app)
        XCTAssertEqual(sort.buttons.count, 4)

        choose("溢价", in: sort, of: app)
        waitUntilOrder(
            [
                "513110", "513390", "159941", "513300", "159660", "513100", "513870", "159632", "159513", "159696",
                "159659", "159501",
            ],
            "溢价从低到高", in: app)
        choose("增长", in: sort, of: app)
        waitUntilOrder(
            [
                "513870", "159501", "159941", "513390", "513300", "159632", "513100", "159659", "159660", "159696",
                "159513", "513110",
            ],
            "增长从高到低", in: app)
        choose("费率", in: sort, of: app)
        waitUntilOrder(
            [
                "159501", "513100", "513300", "159659", "159941", "159696", "159632", "513390", "159660", "159513",
                "513110", "513870",
            ],
            "费率从低到高，同费率的保持名单里的顺序", in: app)
        attachScreenshot("fund-etf-light-standard-sorted-by-fee")
        choose("含金量", in: sort, of: app)
        waitUntilOrder(byReal, "含金量从高到低", in: app)
    }

    @MainActor
    func testNavDatesThatDifferFromTheRestAreFlagged() {
        let app = launch(.light, .standard)
        let stale = item("fund.etf.row.159513", in: app)
        reveal(stale, in: app)
        XCTAssertTrue(stale.label.hasSuffix("1.4863 → 1.6149（12-04）"), stale.label)
        attachScreenshot("fund-etf-light-standard-odd-nav-date")
        let earlyBase = item("fund.etf.row.159660", in: app)
        reveal(earlyBase, in: app)
        XCTAssertTrue(earlyBase.label.hasSuffix("1.4478（12-30） → 1.5781"), earlyBase.label)
        attachScreenshot("fund-etf-light-standard-odd-base-date")
        let normal = item("fund.etf.row.513390", in: app)
        XCTAssertFalse(normal.label.contains("（"), normal.label)
    }

    @MainActor
    func testRefreshButtonReadsAgain() {
        let app = launch(.light, .standard)
        let refresh = item("fund.etf.refresh", in: app)
        reveal(refresh, in: app)
        XCTAssertEqual(refresh.label, "刷新纳指 ETF")
        tapWhenSettled(refresh)
        // 夹具每次都回同一份：读完之后内容还在，按钮也回到可点。
        XCTAssertTrue(item("fund.etf.meta", in: app).waitForExistence(timeout: 8))
        XCTAssertEqual(rowIDs(in: app).count, 12)
        XCTAssertTrue(refresh.isEnabled)
    }

    // MARK: 部分缺项

    @MainActor
    func testPartialDataShowsDashesAndANotice() {
        let app = launch(.light, .standard, scenario: "etf-partial")
        let notice = item("fund.etf.notice", in: app)
        reveal(notice, in: app)
        XCTAssertEqual(notice.label, "部分数据暂未更新")
        XCTAssertFalse(app.staticTexts["HTTP 502"].exists, "告警的原文不给用户看")
        XCTAssertEqual(item("fund.etf.winner.lowest_fee", in: app).label, "费率最低，嘉实，0.60%", "国泰没有费率，只剩嘉实")
        attachScreenshot("fund-etf-partial-light-standard-top")

        // 有名次的九只在前，缺含金量的三只（嘉实、国泰、招商）按名单里的顺序排在最后。
        XCTAssertEqual(
            rowIDs(in: app),
            [
                "513390", "513110", "159941", "513300", "159660", "513870", "159632", "159513", "159696", "159501",
                "513100", "159659",
            ])
        let blank = item("fund.etf.row.513100", in: app)
        reveal(blank, in: app)
        XCTAssertEqual(blank.label, "国泰，513100.SH，暂无名次，含金量 —，增长 —，溢价 —，费率 —，— → —")
        XCTAssertEqual(
            item("fund.etf.row.159501", in: app).label,
            "嘉实，159501.SZ，暂无名次，费率最低，含金量 —，增长 +9.45%，溢价 —，费率 0.60%，1.6636 → 1.8208")
        let noFee = item("fund.etf.row.513300", in: app)
        XCTAssertTrue(noFee.label.contains("，费率 —，"), "没有费率的写破折号：\(noFee.label)")
        XCTAssertTrue(noFee.label.contains("含金量 +6.20，增长 +9.30%，溢价 +3.10%"), "其余照写：\(noFee.label)")
        attachScreenshot("fund-etf-partial-light-standard-rows")
    }

    @MainActor
    func testPartialDataDark() {
        let app = launch(.dark, .standard, scenario: "etf-partial")
        reveal(item("fund.etf.notice", in: app), in: app)
        attachScreenshot("fund-etf-partial-dark-standard-top")
        reveal(item("fund.etf.row.513100", in: app), in: app)
        attachScreenshot("fund-etf-partial-dark-standard-rows")
    }

    // MARK: 整块读不到与空

    @MainActor
    func testWholeFailureExplainsAndOffersRetry() {
        let app = launch(.light, .standard, scenario: "etf-failed")
        let alert = item("inlineAlert", in: app)
        reveal(alert, in: app)
        XCTAssertTrue(app.staticTexts["无法读取纳指 ETF"].exists)
        XCTAssertTrue(app.staticTexts["取不到纳指 ETF 数据，请稍后再试"].exists, "写服务器的原话")
        XCTAssertTrue(item("fund.summary.value", in: app).exists, "纳指 ETF 读不到不影响持仓")
        XCTAssertTrue(item("fund.returns.range", in: app).exists, "也不影响收益")
        XCTAssertFalse(item("fund.etf.sort", in: app).exists)
        XCTAssertEqual(rowIDs(in: app), [])
        attachScreenshot("fund-etf-error-light-standard")

        app.buttons["重试"].tap()
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12), "夹具一直是失败的：重试后仍是失败提示")
    }

    @MainActor
    func testWholeFailureDark() {
        let app = launch(.dark, .standard, scenario: "etf-failed")
        reveal(item("inlineAlert", in: app), in: app)
        attachScreenshot("fund-etf-error-dark-standard")
    }

    @MainActor
    func testAnEmptyListSaysSo() {
        let app = launch(.light, .standard, scenario: "etf-empty")
        let hint = app.staticTexts["暂无数据"]
        reveal(hint, in: app)
        XCTAssertFalse(item("fund.etf.sort", in: app).exists)
        XCTAssertEqual(rowIDs(in: app), [])
        attachScreenshot("fund-etf-empty-light-standard")
    }

    // MARK: 深色与大字号

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        reveal(item("fund.etf.meta", in: app), in: app)
        attachScreenshot("fund-etf-dark-standard-top")
        reveal(item("fund.etf.row.513110", in: app), in: app)
        attachScreenshot("fund-etf-dark-standard-rows")
    }

    @MainActor
    func testAccessibilityXL() {
        let app = launch(.light, .xl)
        let meta = item("fund.etf.meta", in: app)
        reveal(meta, in: app)
        XCTAssertEqual(meta.label, "2025 年末起 · 净值 12-07 · 行情 12-08 15:00")
        XCTAssertEqual(item("fund.etf.winner.lowest_fee", in: app).label, "费率最低，嘉实、国泰，0.60%")
        XCTAssertEqual(rowIDs(in: app), byReal, "大字号下卡片上下排，十二只仍然都在")
        attachScreenshot("fund-etf-light-xl-top")

        // 大字号下分段控件换成点开的菜单，选项的字能跟着放大。
        let sort = item("fund.etf.sort", in: app)
        reveal(sort, in: app)
        choose("溢价", in: sort, of: app)
        waitUntilOrder(
            [
                "513110", "513390", "159941", "513300", "159660", "513100", "513870", "159632", "159513", "159696",
                "159659", "159501",
            ],
            "溢价从低到高", in: app)
        reveal(item("fund.etf.row.513110", in: app), in: app)
        attachScreenshot("fund-etf-light-xl-rows")
    }

    // MARK: 帮手

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool(
            "fund", appearance, size, scenario: scenario,
            arguments: ["-fund.sort", "", "-fund.holdings.open", ""])
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// rowIDs 是页面上基金卡片的基金代码，按从上到下的顺序。
    @MainActor
    private func rowIDs(in app: XCUIApplication) -> [String] {
        let prefix = "fund.etf.row."
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
        return rows.allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { String($0.identifier.dropFirst(prefix.count)) }
    }

    /// waitUntilOrder 等卡片排成预期的顺序：点了排序之后重排是一瞬间的事，但界面测试读到的那一刻不一定已经完成。
    @MainActor
    private func waitUntilOrder(
        _ expected: [String], _ message: String, in app: XCUIApplication, timeout: TimeInterval = 6
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while rowIDs(in: app) != expected, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertEqual(rowIDs(in: app), expected, message)
    }

    /// choose 在分段控件里点一段；无障碍字号下它是点开的菜单，先点开再点菜单项。
    @MainActor
    private func choose(_ title: String, in picker: XCUIElement, of app: XCUIApplication) {
        let segment = picker.buttons[title]
        if segment.exists {
            tapWhenSettled(segment)
        } else {
            tapWhenSettled(picker)
            tapWhenSettled(app.buttons[title])
        }
    }

    /// reveal 滑动页面，直到元素点得到：元素在屏幕上半以上就往下拉，否则往上推。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 14) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要点的元素得先出现：\(element)")
        for _ in 0..<attempts where !element.isHittable {
            if element.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
        }
    }
}
