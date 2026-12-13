import XCTest

/// 币安界面测试（K 线与订阅）：夹具回放（`Fixtures/binance/klines-*.json`、`cross-*.json`），不连真实服务器，更不会下单。
/// 展开后只有周期选择、三条均线的读数、图、订阅开关四样；图上的 K 线读数不单独摆出来，读屏软件读的是图的值
/// （先说这一屏是哪一段，再说最新的或点中的那一根），所以这里经图的值核对「哪一根」。
/// 默认是十五分钟线、没有订阅，最后一根收在 612.34，与行情卡上的最新价一致（叠上顶部的价格之后图上不变）；
/// `cross-3m` 是已经订阅着三分钟线，`kline-empty` 是云服务没有 K 线，`kline-error` 是读 K 线失败，
/// `cross-read-error`、`cross-save-error` 是订阅读或存失败。
final class BinanceKlineTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// latest15m 是十五分钟线最新一根的读数：夹具里的 K 线逐根连着，最后一根开盘在北京时间 12 月 8 日 18:30。
    private static let latest15m = "12-08 18:30 · 开 612.03 · 高 612.60 · 低 611.92 · 收 612.34"
    private static let barPattern =
        #"^\d{2}-\d{2} \d{2}:\d{2} · 开 \d{3}\.\d{2} · 高 \d{3}\.\d{2} · 低 \d{3}\.\d{2} · 收 \d{3}\.\d{2}$"#

    // MARK: 折叠与展开

    @MainActor
    func testChartStartsCollapsedAndOpensToTheLatestBar() {
        let app = launch(.light, .standard)
        let toggle = item("binance.chart.toggle", in: app)
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠")
        XCTAssertFalse(item("binance.chart", in: app).exists, "折叠时图不在视图里，也就不会去读 K 线")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "已展开")

        waitForChart(in: app, where: "value ENDSWITH '\(Self.latest15m)'", "读到之后，读数是最新一根")
        for (period, name) in [(5, "EMA(5)"), (15, "EMA(15)"), (30, "EMA(30)")] {
            let average = item("binance.chart.ema.\(period)", in: app)
            XCTAssertTrue(average.exists, name)
            XCTAssertEqual(average.label, name)
            let text = average.value as? String ?? ""
            XCTAssertNotNil(text.range(of: #"^\d{3}\.\d{2}$"#, options: .regularExpression), "\(name) 有值：\(text)")
        }
        let chart = item("binance.chart", in: app)
        XCTAssertTrue(chart.exists)
        XCTAssertEqual(chart.label, "K 线图，含 EMA(5)、EMA(15)、EMA(30) 三条均线")
        XCTAssertEqual(chart.value as? String, "图上是 12-08 03:45 到 12-08 18:30；\(Self.latest15m)")
        XCTAssertTrue(app.segmentedControls["binance.chart.interval"].buttons["15分"].isSelected, "默认看十五分钟线")
        XCTAssertFalse(item("binance.chart.latest", in: app).exists, "贴着最新，没有「回到最新」")
        attachScreenshot("binance-chart-light-standard")
        reveal(app.switches["binance.cross.switch"], in: app)
        attachScreenshot("binance-chart-light-standard-cross")
    }

    /// 展开之后只有四样：周期、均线读数、图、订阅开关；图上方没有 K 线读数，开关下面没有说明。
    @MainActor
    func testTheOpenedChartKeepsOnlyTheFourParts() {
        let app = launch(.light, .standard)
        open(app)
        waitForChart(in: app, where: "value ENDSWITH '\(Self.latest15m)'", "读到之后才算展开完")
        XCTAssertTrue(app.segmentedControls["binance.chart.interval"].exists)
        XCTAssertTrue(item("binance.chart.ema.5", in: app).exists)
        XCTAssertTrue(item("binance.chart", in: app).exists)
        reveal(app.switches["binance.cross.switch"], in: app)
        XCTAssertFalse(item("binance.chart.bar", in: app).exists, "图上方没有单独的 K 线读数")
        XCTAssertFalse(item("binance.cross.explain", in: app).exists, "开关下面没有说明文字")
        XCTAssertFalse(item("binance.cross.elsewhere", in: app).exists)
    }

    @MainActor
    func testCollapsingTheChartTakesItAway() {
        let app = launch(.light, .standard)
        open(app)
        let toggle = item("binance.chart.toggle", in: app)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "已折叠")
        waitUntilGone(item("binance.chart", in: app), "收起后图不在视图里")
        XCTAssertFalse(app.switches["binance.cross.switch"].exists, "订阅开关跟图一起收起")
    }

    // MARK: 周期

    @MainActor
    func testEachIntervalReadsItsOwnBars() {
        let app = launch(.light, .standard)
        open(app)
        let picker = app.segmentedControls["binance.chart.interval"]
        reveal(picker, in: app)

        choose("3分", in: picker, of: app)
        waitForChart(
            in: app, where: "value ENDSWITH '12-08 18:39 · 开 612.45 · 高 612.55 · 低 612.32 · 收 612.34'", "三分钟线的最后一根")
        attachScreenshot("binance-chart-3m-light-standard")
        choose("4小时", in: picker, of: app)
        waitForChart(
            in: app, where: "value ENDSWITH '12-08 16:00 · 开 610.95 · 高 612.85 · 低 610.73 · 收 612.34'", "四小时线的最后一根")
        choose("1天", in: picker, of: app)
        waitForChart(
            in: app, where: "value ENDSWITH '2026-12-08 · 开 615.77 · 高 617.87 · 低 611.70 · 收 612.34'",
            "日线的读数写日期，不写时刻")
        attachScreenshot("binance-chart-1d-light-standard")
        choose("15分", in: picker, of: app)
        waitForChart(in: app, where: "value ENDSWITH '\(Self.latest15m)'", "回到十五分钟线")
    }

    // MARK: 点选

    @MainActor
    func testTappingTheChartReadsThatBar() {
        let app = launch(.light, .standard)
        open(app)
        let chart = item("binance.chart", in: app)
        reveal(chart, in: app)
        XCTAssertEqual(bar(of: chart), Self.latest15m)
        let average = item("binance.chart.ema.5", in: app)
        let latestAverage = average.value as? String

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        waitForChart(in: app, where: "NOT (value ENDSWITH '\(Self.latest15m)')", "点一下图，读数换成那一根", timeout: 6)
        XCTAssertNotNil(bar(of: chart).range(of: Self.barPattern, options: .regularExpression), bar(of: chart))
        XCTAssertNotEqual(average.value as? String, latestAverage, "均线的读数也换成那一根上的")
        XCTAssertFalse(item("binance.chart.latest", in: app).exists, "点选不翻图")
        attachScreenshot("binance-chart-selected-light-standard")

        spot.tap()
        waitForChart(in: app, where: "value ENDSWITH '\(Self.latest15m)'", "再点同一处取消，读数回到最新一根", timeout: 6)
        XCTAssertEqual(average.value as? String, latestAverage)
    }

    // MARK: 往回翻

    @MainActor
    func testDraggingSidewaysShowsEarlierBarsAndTheButtonBringsYouBack() {
        let app = launch(.light, .standard)
        open(app)
        let chart = item("binance.chart", in: app)
        reveal(chart, in: app)
        let before = chart.value as? String
        XCTAssertFalse(item("binance.chart.latest", in: app).exists)

        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)

        let latest = item("binance.chart.latest", in: app)
        XCTAssertTrue(latest.waitForExistence(timeout: 6), "往回翻之后出现「回到最新」")
        let after = chart.value as? String ?? ""
        XCTAssertNotEqual(after, before)
        XCTAssertFalse(after.contains("到 12-08 18:30；"), "这一屏已经不到最新一根：\(after)")
        XCTAssertEqual(bar(of: chart), Self.latest15m, "读数仍是最新一根")
        attachScreenshot("binance-chart-panned-light-standard")

        reveal(latest, in: app)
        tapWhenSettled(latest)
        waitUntilGone(latest, "回到最新之后按钮消失")
        XCTAssertEqual(chart.value as? String, before)
    }

    @MainActor
    func testDraggingTheChartVerticallyStillScrollsThePage() {
        let app = launch(.light, .standard)
        open(app)
        let chart = item("binance.chart", in: app)
        reveal(chart, in: app)
        let before = chart.frame.midY
        let value = chart.value as? String

        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -1.2))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(before - chart.frame.midY, 50, "从图上慢速上拖，页面要跟着滚动")
        XCTAssertEqual(chart.value as? String, value, "竖着拖不翻图")
        XCTAssertFalse(item("binance.chart.latest", in: app).exists)
    }

    // MARK: 金叉死叉订阅

    @MainActor
    func testSubscribingAndCancelling() {
        let app = launch(.light, .standard)
        open(app)
        let toggle = app.switches["binance.cross.switch"]
        reveal(toggle, in: app)
        XCTAssertTrue(toggle.label.contains("订阅金叉死叉（15分）"), toggle.label)
        XCTAssertEqual(toggle.value as? String, "0", "夹具里没有订阅")
        XCTAssertFalse(item("binance.cross.failure", in: app).exists)

        tapSwitch(toggle)
        waitUntil(toggle, "value == '1'", "订阅成功，开关是开的")
        attachScreenshot("binance-cross-on-light-standard")
        tapSwitch(toggle)
        waitUntil(toggle, "value == '0'", "关掉就是取消订阅")
    }

    /// 订阅着三分钟线时，十五分钟线下面的开关是关的，切到三分钟线它就是开的；页面不再另写一句「现在订阅的是…」。
    @MainActor
    func testTheSwitchIsOnlyOnUnderTheSubscribedInterval() {
        let app = launch(.light, .standard, scenario: "cross-3m")
        open(app)
        let toggle = app.switches["binance.cross.switch"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0", "开关只在订阅的那个周期下面是开的")
        XCTAssertFalse(item("binance.cross.elsewhere", in: app).exists, "没有「现在订阅的是…」那句")
        attachScreenshot("binance-cross-elsewhere-light-standard")

        let picker = app.segmentedControls["binance.chart.interval"]
        reveal(picker, in: app)
        choose("3分", in: picker, of: app)
        reveal(toggle, in: app)
        waitUntil(toggle, "value == '1'", "看着三分钟线时，开关是开的", timeout: 8)
        XCTAssertTrue(toggle.label.contains("订阅金叉死叉（3分）"), toggle.label)
    }

    @MainActor
    func testTurningItOnMovesTheSubscriptionHere() {
        let app = launch(.light, .standard, scenario: "cross-3m")
        open(app)
        let toggle = app.switches["binance.cross.switch"]
        let picker = app.segmentedControls["binance.chart.interval"]
        reveal(picker, in: app)

        // 先到订阅着的三分钟线上看一眼，确认订阅读到了。
        choose("3分", in: picker, of: app)
        reveal(toggle, in: app)
        waitUntil(toggle, "value == '1'", "先读到订阅着三分钟线", timeout: 8)

        reveal(picker, in: app)
        choose("15分", in: picker, of: app)
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0")
        tapSwitch(toggle)
        waitUntil(toggle, "value == '1'", "改订到十五分钟线")

        reveal(picker, in: app)
        choose("3分", in: picker, of: app)
        reveal(toggle, in: app)
        waitUntil(toggle, "value == '0'", "只能订阅一个周期：订了这个，三分钟线下面就关了")
    }

    @MainActor
    func testSubscriptionReadFailureIsSaidAndTheSwitchStillWorks() {
        let app = launch(.light, .standard, scenario: "cross-read-error")
        open(app)
        let toggle = app.switches["binance.cross.switch"]
        reveal(toggle, in: app)
        let failure = item("binance.cross.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 8))
        XCTAssertEqual(failure.label, "服务器出错了")
        XCTAssertTrue(toggle.isEnabled, "读失败只说一声，开关仍可试着用")
        attachScreenshot("binance-cross-read-failure-light-standard")

        tapSwitch(toggle)
        waitUntil(toggle, "value == '1'", "试着订阅成功了")
        waitUntilGone(failure, "成功之后失败说明消失")
    }

    @MainActor
    func testSaveFailurePutsTheSwitchBackAndSaysWhy() {
        let app = launch(.light, .standard, scenario: "cross-save-error")
        open(app)
        let toggle = app.switches["binance.cross.switch"]
        reveal(toggle, in: app)
        waitUntil(toggle, "isEnabled == true", "读完订阅之后开关才可用", timeout: 8)
        tapSwitch(toggle)
        let failure = item("binance.cross.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 8))
        XCTAssertEqual(failure.label, "服务器出错了")
        XCTAssertEqual(toggle.value as? String, "0", "保存失败，开关退回关着")
        attachScreenshot("binance-cross-save-failure-light-standard")
    }

    // MARK: 读不到 K 线

    @MainActor
    func testNoBarsSaysTheCloudHasNone() {
        let app = launch(.light, .standard, scenario: "kline-empty")
        open(app)
        let note = item("binance.chart.note", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertEqual(note.label, "云服务还没有这个周期的 K 线。")
        XCTAssertEqual(item("binance.chart.ema.5", in: app).value as? String, "—", "没有 K 线时均线的读数写破折号")
        XCTAssertFalse(item("binance.chart", in: app).exists)
        XCTAssertFalse(item("binance.chart.failure", in: app).exists)
        attachScreenshot("binance-chart-empty-light-standard")
    }

    @MainActor
    func testReadFailureSaysWhyAndKeepsRetrying() {
        let app = launch(.light, .standard, scenario: "kline-error")
        open(app)
        let failure = item("binance.chart.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(failure.label.hasPrefix("K 线暂时读不到：连不上云服务："), failure.label)
        XCTAssertTrue(failure.label.hasSuffix("；每隔几秒会自动重试。"), failure.label)
        XCTAssertEqual(item("binance.chart.ema.30", in: app).value as? String, "—", "没读到过，均线的读数写破折号")
        XCTAssertFalse(item("binance.chart", in: app).exists, "没读到过就没有图")
        XCTAssertFalse(item("binance.chart.note", in: app).exists, "读失败了，图的位置不再写「正在读取」")
        attachScreenshot("binance-chart-failure-light-standard")
    }

    // MARK: 深色与大字号

    @MainActor
    func testChartDark() {
        let app = launch(.dark, .standard)
        open(app)
        let chart = item("binance.chart", in: app)
        reveal(chart, in: app)
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        waitForChart(in: app, where: "NOT (value ENDSWITH '\(Self.latest15m)')", "先点中一根", timeout: 6)
        attachScreenshot("binance-chart-dark-standard")
        reveal(app.switches["binance.cross.switch"], in: app)
        attachScreenshot("binance-chart-dark-standard-cross")
    }

    @MainActor
    func testChartAccessibilityXL() {
        let app = launch(.light, .xl)
        open(app)
        let picker = item("binance.chart.interval", in: app)
        reveal(picker, in: app)
        XCTAssertFalse(app.segmentedControls["binance.chart.interval"].exists, "大字号下周期选择是点开的菜单")
        waitForChart(in: app, where: "value ENDSWITH '\(Self.latest15m)'", "读到了")
        attachScreenshot("binance-chart-light-xl")
        let chart = item("binance.chart", in: app)
        reveal(chart, in: app)
        attachScreenshot("binance-chart-light-xl-plot")
        reveal(app.switches["binance.cross.switch"], in: app)
        attachScreenshot("binance-chart-light-xl-cross")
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

    /// open 展开「K 线图」一节。
    @MainActor
    private func open(_ app: XCUIApplication) {
        let toggle = item("binance.chart.toggle", in: app)
        reveal(toggle, in: app)
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "已展开")
    }

    /// bar 取出图的值里的后半句：图的值是「图上是 … 到 …；<最新的或点中的那一根>」，后半句就是那一根的读数。
    @MainActor
    private func bar(of chart: XCUIElement) -> String {
        (chart.value as? String ?? "").components(separatedBy: "；").last ?? ""
    }

    /// waitForChart 等一个值满足条件（NSPredicate 格式）的图出现。换周期的当口图会换成「正在读取」，
    /// 此刻去读一个不在的元素的值会直接记失败，所以按「找得到这样一个图」来等。
    @MainActor
    private func waitForChart(
        in app: XCUIApplication, where format: String, _ message: String, timeout: TimeInterval = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let match = app.descendants(matching: .any).matching(identifier: "binance.chart")
            .matching(NSPredicate(format: format)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: timeout), message, file: file, line: line)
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

    /// tapSwitch 点开关本身：开关一行是「名字在左、开关在右」，点正中会落在名字上，所以点最右边。
    @MainActor
    private func tapSwitch(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "开关要先出现")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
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
