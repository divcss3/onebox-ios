import XCTest

/// 服务器监控界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：切换范围、搜索之后服务器按查询参数回的是对应的那一份，读数不会随时间变化；
/// 所以这里验的是各部分的样子、折叠与标签切换、查询有没有按预期发出去，以及读不到时的几种提示。
final class MonitorTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 概览与趋势

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        let machine = item("monitor.machine", in: app)
        XCTAssertTrue(machine.waitForExistence(timeout: 12))
        XCTAssertEqual(
            machine.label, "box-demo · debian 12.7 · 内核 6.1.0-example · 已运行 14 天 6 小时", "机器说明要写主机名、系统、内核与运行时长")
        XCTAssertEqual(item("monitor.cpu.value", in: app).label, "23.4%")
        XCTAssertEqual(item("monitor.memory.value", in: app).label, "40.5%")
        XCTAssertTrue(item("monitor.network.down", in: app).label.contains("2.5 MB/s"))
        XCTAssertEqual(item("monitor.disk.value", in: app).label, "43.1%", "磁盘卡看根分区")
        XCTAssertFalse(item("monitor.stale", in: app).exists, "读数是新的，不提示过期")
        attachScreenshot("monitor-default-light-standard")

        XCTAssertTrue(app.segmentedControls["monitor.range"].buttons["实时"].isSelected, "默认看实时")
        let cpuChart = item("monitor.trend.cpu.chart", in: app)
        reveal(cpuChart, in: app)
        XCTAssertTrue(cpuChart.exists)
        XCTAssertTrue(item("monitor.trend.cpu.cpu", in: app).label.contains("总使用率"), "图例旁边要写名字")
        XCTAssertTrue(item("monitor.trend.cpu.cpu", in: app).label.contains("%"), "图例旁边要写当前读数")
        attachScreenshot("monitor-default-light-trends")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-default-dark-standard")
        reveal(item("monitor.trend.cpu.chart", in: app), in: app)
        attachScreenshot("monitor-default-dark-trends")
        reveal(item("monitor.trend.network.chart", in: app), in: app)
        attachScreenshot("monitor-default-dark-network")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("monitor.range", in: app).exists, "大字号下范围选择换成菜单，仍然在")
        attachScreenshot("monitor-default-light-xl")
        app.swipeUp()
        attachScreenshot("monitor-default-light-xl-scrolled")
        reveal(item("monitor.trend.cpu.chart", in: app), in: app)
        attachScreenshot("monitor-default-light-xl-trends")
    }

    @MainActor
    func testEveryTrendHasItsChart() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        for id in ["cpu", "memory", "network", "disk", "load"] {
            let chart = item("monitor.trend.\(id).chart", in: app)
            reveal(chart, in: app)
            XCTAssertTrue(chart.exists, "「\(id)」的图要在")
            XCTAssertFalse(item("monitor.trend.\(id).empty", in: app).exists, "夹具里有数据，不该写暂无数据")
        }
        XCTAssertTrue(item("monitor.trend.memory.mem", in: app).label.contains("已用"))
        XCTAssertTrue(item("monitor.trend.memory.cache", in: app).label.contains("缓存"))
        XCTAssertTrue(item("monitor.trend.network.rx", in: app).label.contains("下行"))
        attachScreenshot("monitor-trends-light-standard")
    }

    // MARK: 加载中

    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, .standard, scenario: "loading")
        let skeletons = app.descendants(matching: .any).matching(identifier: "loadState.loading")
        XCTAssertTrue(skeletons.firstMatch.waitForExistence(timeout: 12))
        XCTAssertGreaterThanOrEqual(skeletons.count, 4, "CPU、内存、网络、磁盘各是一块骨架")
        XCTAssertFalse(item("monitor.cpu.value", in: app).exists, "还没读到就没有读数")
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "加载中不用转圈")
        XCTAssertTrue(item("monitor.power", in: app).exists, "电源不依赖读数，加载时也在")
        attachScreenshot("monitor-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch
                .waitForExistence(timeout: 12))
        attachScreenshot("monitor-loading-dark-standard")
    }

    // MARK: 时间范围

    /// 范围只管趋势里的图：选择器放在趋势的标题与第一张图之间，换了范围，图就在手边。
    @MainActor
    func testRangePickerSitsBetweenTheTrendsHeaderAndTheFirstChart() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let header = item("monitor.trendsHeader", in: app)
        let range = app.segmentedControls["monitor.range"]
        let firstChart = item("monitor.trend.cpu", in: app)
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertTrue(range.waitForExistence(timeout: 10))
        XCTAssertTrue(firstChart.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(range.frame.minY, header.frame.maxY, "范围选择在趋势标题下面")
        XCTAssertLessThanOrEqual(range.frame.maxY, firstChart.frame.minY, "也在第一张图上面")
        XCTAssertGreaterThan(range.frame.minY, item("monitor.overview", in: app).frame.maxY, "概览读数是实时的，不受范围管")
        reveal(range, in: app)
        attachScreenshot("monitor-range-light-standard")
    }

    @MainActor
    func testSwitchingTheRangeChangesTheWindow() {
        let app = launch(.light, .standard)
        let range = app.segmentedControls["monitor.range"]
        XCTAssertTrue(range.waitForExistence(timeout: 12))
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        for (label, window) in [("1 小时", "最近 1 小时"), ("24 小时", "最近 24 小时"), ("7 天", "最近 7 天"), ("实时", "最近 5 分钟")] {
            reveal(range, in: app)
            tapWhenSettled(range.buttons[label])
            XCTAssertTrue(range.buttons[label].isSelected)
            let header = item("monitor.trendsHeader", in: app)
            reveal(header, in: app)
            waitUntil(header, "label CONTAINS '\(window)'", "趋势标题旁要写明现在看的是「\(window)」", timeout: 8)
        }
    }

    @MainActor
    func testWeekRangeShowsItsCharts() {
        let app = launch(.light, .standard)
        let range = app.segmentedControls["monitor.range"]
        XCTAssertTrue(range.waitForExistence(timeout: 12))
        tapWhenSettled(range.buttons["7 天"])
        let chart = item("monitor.trend.cpu.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        attachScreenshot("monitor-range-week-light-standard")
    }

    // MARK: 各核心

    @MainActor
    func testCoresExpandAndCollapse() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.cores.toggle"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠", "各核心默认收起")
        XCTAssertTrue(toggle.label.contains("各核心使用率"))
        XCTAssertTrue(toggle.label.contains("平均 23.4%"), "收起时就能看到平均值")
        XCTAssertFalse(item("monitor.cores.list", in: app).exists)

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        let list = item("monitor.cores.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["核心 0"].exists)
        XCTAssertTrue(app.staticTexts["核心 7"].exists, "夹具里有 8 个核心")
        XCTAssertTrue(app.staticTexts["31.2%"].exists)
        attachScreenshot("monitor-cores-light-standard")

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已折叠")
        waitUntilGone(list, "收起后核心列表不在")
    }

    @MainActor
    func testCoresDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.cores.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertTrue(item("monitor.cores.list", in: app).waitForExistence(timeout: 5))
        attachScreenshot("monitor-cores-dark-standard")
    }

    @MainActor
    func testCoresAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.cores.toggle"]
        reveal(toggle, in: app, swipes: 30)
        tapWhenSettled(toggle)
        XCTAssertTrue(item("monitor.cores.list", in: app).waitForExistence(timeout: 5))
        attachScreenshot("monitor-cores-light-xl")
    }

    // MARK: 明细

    @MainActor
    func testDetailTabs() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let tabs = app.segmentedControls["monitor.details.tabs"]
        reveal(tabs, in: app, swipes: 24)
        XCTAssertTrue(tabs.buttons["磁盘分区"].isSelected, "默认是磁盘分区")
        XCTAssertTrue(item("monitor.partition./", in: app).exists)
        XCTAssertTrue(item("monitor.partition./data", in: app).exists)
        XCTAssertTrue(has("—", in: item("monitor.partition./boot/efi", in: app)), "没有 inode 读数的分区写破折号")
        XCTAssertTrue(has("81.9%", in: item("monitor.partition./data", in: app)), "占用率要写出来，不只靠条")
        attachScreenshot("monitor-details-disk-light-standard")

        tapWhenSettled(tabs.buttons["网络接口"])
        XCTAssertTrue(item("monitor.interfaces", in: app).waitForExistence(timeout: 5))
        let eth0 = item("monitor.interface.eth0", in: app)
        XCTAssertTrue(has("计入总量", in: eth0))
        XCTAssertTrue(has("192.0.2.10/24", in: eth0), "地址要列出来")
        XCTAssertTrue(has("不计入总量", in: item("monitor.interface.docker0", in: app)))
        XCTAssertTrue(has("停用", in: item("monitor.interface.wlan0", in: app)), "停用的接口要写出来，不只靠颜色")
        attachScreenshot("monitor-details-network-light-standard")

        tapWhenSettled(tabs.buttons["主机硬件"])
        let host = item("monitor.host", in: app)
        XCTAssertTrue(host.waitForExistence(timeout: 5))
        XCTAssertTrue(has("Example CPU @ 3.00GHz", in: host))
        XCTAssertTrue(has("4 物理 · 8 逻辑", in: host))
        attachScreenshot("monitor-details-host-light-standard")
    }

    @MainActor
    func testDetailsDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let tabs = app.segmentedControls["monitor.details.tabs"]
        reveal(tabs, in: app, swipes: 24)
        attachScreenshot("monitor-details-disk-dark-standard")
        tapWhenSettled(tabs.buttons["网络接口"])
        XCTAssertTrue(item("monitor.interfaces", in: app).waitForExistence(timeout: 5))
        attachScreenshot("monitor-details-network-dark-standard")
    }

    @MainActor
    func testDetailsAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let tabs = item("monitor.details.tabs", in: app)
        reveal(tabs, in: app, swipes: 40)
        XCTAssertTrue(tabs.exists, "大字号下标签换成菜单，仍然在")
        attachScreenshot("monitor-details-light-xl")
    }

    // MARK: 进程

    @MainActor
    func testProcessesAreFoldedUntilOpened() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.processes.toggle"]
        reveal(toggle, in: app, swipes: 30)
        XCTAssertEqual(toggle.value as? String, "已折叠", "进程默认收起")
        XCTAssertFalse(item("monitor.processes.list", in: app).exists, "收起时不渲染也不请求进程表")

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        let list = item("monitor.processes.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 8))
        XCTAssertEqual(item("monitor.processes.summary", in: app).label, "共 213 个 · 运行 2 个")
        XCTAssertTrue(item("monitor.process.1832", in: app).label.contains("onebox-server"))
        XCTAssertTrue(item("monitor.process.1832", in: app).label.contains("6.8%"))
        XCTAssertTrue(item("monitor.process.2204", in: app).label.contains("运行"), "状态要翻成中文")
        XCTAssertTrue(item("monitor.process.1832", in: app).label.contains("睡眠"))
        let note = item("monitor.processes.truncated", in: app)
        XCTAssertTrue(note.exists, "命中的比显示的多，要提示缩小范围")
        XCTAssertEqual(note.label, "只显示前 20 个，输入进程名或 PID 可以缩小范围")
        reveal(item("monitor.processes.summary", in: app), in: app)
        attachScreenshot("monitor-processes-light-standard")

        tapWhenSettled(toggle)
        waitUntilGone(list, "收起后进程表不在")
    }

    @MainActor
    func testProcessSearch() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.processes.toggle"]
        reveal(toggle, in: app, swipes: 30)
        tapWhenSettled(toggle)
        let search = app.textFields["monitor.processes.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertTrue(item("monitor.process.1832", in: app).waitForExistence(timeout: 8))

        tapWhenSettled(search)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(search.isHittable, "键盘升起后输入框要还看得见，不能被键盘盖住")
        search.typeText("node")
        let summary = item("monitor.processes.summary", in: app)
        waitUntil(summary, "label == '匹配 1 个，共 213 个'", "搜索后概要要写命中几个", timeout: 10)
        XCTAssertTrue(item("monitor.process.3120", in: app).exists)
        XCTAssertFalse(item("monitor.process.1832", in: app).exists, "不在命中里的进程不再显示")
        waitUntilGone(item("monitor.processes.truncated", in: app), "命中的都显示了，不再提示缩小范围")
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot("monitor-processes-search-light-standard")

        search.typeText("\n")
        waitUntilGone(app.keyboards.firstMatch, "回车收起键盘")
        reveal(summary, in: app)
        XCTAssertTrue(item("monitor.process.3120", in: app).isHittable, "键盘收起后命中的进程看得见")
        attachScreenshot("monitor-processes-search-result-light-standard")

        clear(search)
        search.typeText("nomatch")
        XCTAssertTrue(item("monitor.processes.empty", in: app).waitForExistence(timeout: 10), "没有匹配的要说明")
        XCTAssertTrue(app.staticTexts["没有匹配的进程，换个进程名或 PID 试试。"].exists)
        search.typeText("\n")
        waitUntilGone(app.keyboards.firstMatch, "回车收起键盘")
        reveal(summary, in: app)
        attachScreenshot("monitor-processes-empty-light-standard")
    }

    @MainActor
    func testProcessSort() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.processes.toggle"]
        reveal(toggle, in: app, swipes: 30)
        tapWhenSettled(toggle)
        let sort = app.segmentedControls["monitor.processes.sort"]
        XCTAssertTrue(sort.waitForExistence(timeout: 8))
        XCTAssertTrue(sort.buttons["CPU"].isSelected, "默认按 CPU 排")
        tapWhenSettled(sort.buttons["内存"])
        XCTAssertTrue(sort.buttons["内存"].isSelected)
        XCTAssertTrue(item("monitor.process.1650", in: app).waitForExistence(timeout: 10), "按内存排，占得最多的进程出现")
        XCTAssertTrue(
            item("monitor.process.1650", in: app).label.contains("python3 -m similarity_worker"), "很长的命令行要能显示（折行或省略）")
        reveal(item("monitor.processes.sort", in: app), in: app)
        attachScreenshot("monitor-processes-memory-light-standard")
    }

    @MainActor
    func testProcessesDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.processes.toggle"]
        reveal(toggle, in: app, swipes: 30)
        tapWhenSettled(toggle)
        XCTAssertTrue(item("monitor.processes.list", in: app).waitForExistence(timeout: 8))
        reveal(item("monitor.processes.summary", in: app), in: app)
        attachScreenshot("monitor-processes-dark-standard")
    }

    @MainActor
    func testProcessesAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.processes.toggle"]
        reveal(toggle, in: app, swipes: 60)
        tapWhenSettled(toggle)
        XCTAssertTrue(item("monitor.processes.list", in: app).waitForExistence(timeout: 8))
        reveal(item("monitor.processes.summary", in: app), in: app)
        attachScreenshot("monitor-processes-light-xl")
    }

    // MARK: 机箱温度

    @MainActor
    func testCaseIsFoldedUntilOpened() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.case.toggle"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠", "机箱温度默认收起：收起时不向服务器要曲线")
        XCTAssertTrue(toggle.label.contains("机箱温度"))
        XCTAssertFalse(item("monitor.case.temperature", in: app).exists)

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        let reading = item("monitor.case.reading", in: app)
        XCTAssertTrue(reading.waitForExistence(timeout: 10))
        XCTAssertTrue(reading.label.contains("31.4 °C"), "此刻的温度（\(reading.label)）")
        XCTAssertTrue(reading.label.contains("湿度 45.2%"))
        XCTAssertTrue(reading.label.contains("刚刚"), "读数才 3 秒，写刚刚")
        XCTAssertTrue(app.segmentedControls["monitor.case.range"].buttons["24 小时"].isSelected, "默认看最近 24 小时")
        XCTAssertTrue(app.staticTexts["温度 · 最近 24 小时"].exists)
        XCTAssertTrue(app.staticTexts["湿度 · 最近 24 小时"].exists)
        XCTAssertFalse(item("monitor.case.note", in: app).exists, "传感器正常时没有状态说明")
        XCTAssertFalse(item("monitor.case.failure", in: app).exists)
        XCTAssertTrue(item("monitor.case.temperature.value", in: app).label.contains("31.4 °C"), "图例旁写最新读数")
        XCTAssertTrue(item("monitor.case.humidity.value", in: app).label.contains("45.2%"))

        reveal(item("monitor.case.temperature.chart", in: app), in: app)
        XCTAssertTrue(item("monitor.case.temperature.chart", in: app).exists)
        XCTAssertTrue(item("monitor.case.humidity.chart", in: app).exists)
        XCTAssertFalse(item("monitor.case.temperature.empty", in: app).exists, "夹具里有数据，不该写暂无数据")
        attachScreenshot("monitor-case-light-standard")

        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已折叠")
        waitUntilGone(reading, "收起后读数不在")
    }

    @MainActor
    func testCaseRangeChangesTheWindow() {
        let app = launch(.light, .standard)
        openSection("monitor.case", waitingFor: "monitor.case.reading", in: app)
        let range = app.segmentedControls["monitor.case.range"]
        reveal(range, in: app)
        tapWhenSettled(range.buttons["3 天"])
        XCTAssertTrue(range.buttons["3 天"].isSelected)
        XCTAssertTrue(app.staticTexts["温度 · 最近 3 天"].waitForExistence(timeout: 8), "标题旁写明看的是多久")
        XCTAssertTrue(app.staticTexts["湿度 · 最近 3 天"].exists)
        XCTAssertFalse(app.staticTexts["温度 · 最近 24 小时"].exists)
        XCTAssertTrue(item("monitor.case.temperature.chart", in: app).waitForExistence(timeout: 8))
        attachScreenshot("monitor-case-3d-light-standard")

        tapWhenSettled(range.buttons["24 小时"])
        XCTAssertTrue(app.staticTexts["温度 · 最近 24 小时"].waitForExistence(timeout: 8))
    }

    @MainActor
    func testTappingTheCaseChartShowsThatMomentsReadings() {
        let app = launch(.light, .standard)
        openSection("monitor.case", waitingFor: "monitor.case.reading", in: app)
        let chart = item("monitor.case.temperature.chart", in: app)
        let legend = item("monitor.case.temperature.value", in: app)
        reveal(chart, in: app)
        let latest = legend.label
        XCTAssertTrue(latest.contains("31.4 °C"))

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        waitUntil(legend, "label != '\(latest)'", "点一下机箱的图，图例要换成那一格的读数", timeout: 6)
        XCTAssertTrue(legend.label.contains("机箱"), "换的是读数，名字不变")
        attachScreenshot("monitor-case-selected-light-standard")

        spot.tap()
        waitUntil(legend, "label == '\(latest)'", "再点同一处取消，图例回到最新读数", timeout: 6)
    }

    @MainActor
    func testCaseWithoutASensorSaysSoCalmly() {
        let app = launch(.light, .standard, scenario: "no-case-sensor")
        openSection("monitor.case", waitingFor: "monitor.case.note", in: app)
        let note = item("monitor.case.note", in: app)
        XCTAssertTrue(note.label.contains("没有找到 CP2112"), "用服务器自己的话说（\(note.label)）")
        XCTAssertFalse(item("monitor.case.reading", in: app).exists, "没有读数可写")
        XCTAssertFalse(item("monitor.case.failure", in: app).exists, "没插传感器是出厂的样子，不是失败")
        let empty = item("monitor.case.temperature.empty", in: app)
        reveal(empty, in: app)
        XCTAssertTrue(empty.exists, "一个点都没有时写暂无数据，而不是画一张空图")
        XCTAssertTrue(item("monitor.case.humidity.empty", in: app).exists)
        XCTAssertFalse(item("monitor.case.temperature.chart", in: app).exists)
        attachScreenshot("monitor-case-absent-light-standard")
    }

    @MainActor
    func testCaseDark() {
        let app = launch(.dark, .standard)
        openSection("monitor.case", waitingFor: "monitor.case.reading", in: app)
        reveal(item("monitor.case.temperature.chart", in: app), in: app)
        attachScreenshot("monitor-case-dark-standard")
    }

    @MainActor
    func testCaseAccessibilityXL() {
        let app = launch(.light, .xl)
        openSection("monitor.case", waitingFor: "monitor.case.reading", in: app)
        XCTAssertTrue(item("monitor.case.range", in: app).exists, "大字号下范围选择换成菜单，仍然在")
        reveal(item("monitor.case.range", in: app), in: app)
        attachScreenshot("monitor-case-light-xl")
        reveal(item("monitor.case.temperature.chart", in: app), in: app)
        attachScreenshot("monitor-case-light-xl-chart")
    }

    // MARK: 电量

    @MainActor
    func testMeterIsFoldedUntilOpened() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.meter.toggle"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠", "电量默认收起：收起时不向服务器要读数")
        XCTAssertTrue(toggle.label.contains("电量"))
        XCTAssertFalse(item("monitor.meter.tile.power", in: app).exists)

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        let power = item("monitor.meter.tile.power", in: app)
        XCTAssertTrue(power.waitForExistence(timeout: 10))
        XCTAssertTrue(power.label.contains("48.2 W"), "此刻的功率（\(power.label)）")
        XCTAssertTrue(power.label.contains("电压 226.1 V · 电流 0.215 A"), "功率下面写电压与电流")
        let today = item("monitor.meter.tile.today", in: app)
        XCTAssertTrue(today.label.contains("0.512 kWh"))
        XCTAssertTrue(today.label.contains("2026-12-08"), "写明今天是哪一天")
        let month = item("monitor.meter.tile.month", in: app)
        XCTAssertTrue(month.label.contains("3.672 kWh"))
        XCTAssertTrue(month.label.contains("2026 年 12 月"))
        XCTAssertTrue(item("monitor.meter.note", in: app).label.contains("插座已连接"))
        XCTAssertFalse(item("monitor.meter.failure", in: app).exists)
        attachScreenshot("monitor-meter-light-standard")

        reveal(item("monitor.meter.power.chart", in: app), in: app)
        XCTAssertTrue(item("monitor.meter.power.chart", in: app).exists)
        XCTAssertTrue(item("monitor.meter.power.value", in: app).label.contains("48.2 W"), "图例旁写最新的功率")
        XCTAssertTrue(app.staticTexts["功率 · 最近 12 小时"].exists)
        attachScreenshot("monitor-meter-light-standard-power")

        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已折叠")
        waitUntilGone(power, "收起后读数不在")
    }

    @MainActor
    func testUsageByDayShowsTheCurrentMonth() {
        let app = launch(.light, .standard)
        openSection("monitor.meter", waitingFor: "monitor.meter.tile.power", in: app)
        let chart = item("monitor.meter.usage.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        XCTAssertTrue(app.segmentedControls["monitor.meter.usage.by"].buttons["按日"].isSelected, "默认按日")
        XCTAssertEqual(item("monitor.meter.usage.month", in: app).label, "2026 年 12 月")
        XCTAssertEqual(item("monitor.meter.usage.total", in: app).label, "合计 3.672 kWh", "合计是柱子的和")
        XCTAssertTrue(app.buttons["上一个月"].isEnabled)
        XCTAssertFalse(app.buttons["下一个月"].isEnabled, "已经是最新的一个月，不能再往后翻")
        XCTAssertTrue(chart.label.contains("2026 年 12 月每天的用电量，合计 3.672 kWh"), "整张图读作一句话（\(chart.label)）")
        attachScreenshot("monitor-usage-day-light-standard")
    }

    @MainActor
    func testUsageStepsBackAMonthAndForwardAgain() {
        let app = launch(.light, .standard)
        openSection("monitor.meter", waitingFor: "monitor.meter.tile.power", in: app)
        reveal(item("monitor.meter.usage.chart", in: app), in: app)
        tapWhenSettled(app.buttons["上一个月"])
        let month = item("monitor.meter.usage.month", in: app)
        waitUntil(month, "label == '2026 年 11 月'", "翻到上一个月，标题写明是哪个月", timeout: 8)
        waitUntil(item("monitor.meter.usage.total", in: app), "label == '合计 14.096 kWh'", "合计换成十一月的", timeout: 8)
        XCTAssertTrue(app.buttons["下一个月"].isEnabled, "往回翻之后可以再往前")
        attachScreenshot("monitor-usage-previous-light-standard")

        tapWhenSettled(app.buttons["下一个月"])
        waitUntil(month, "label == '2026 年 12 月'", "翻回当月", timeout: 8)
        waitUntil(item("monitor.meter.usage.total", in: app), "label == '合计 3.672 kWh'", "合计换回十二月的", timeout: 8)
        XCTAssertFalse(app.buttons["下一个月"].isEnabled)
    }

    @MainActor
    func testUsageByMonthShowsTheWholeWindow() {
        let app = launch(.light, .standard)
        openSection("monitor.meter", waitingFor: "monitor.meter.tile.power", in: app)
        let by = app.segmentedControls["monitor.meter.usage.by"]
        reveal(by, in: app)
        tapWhenSettled(by.buttons["按月"])
        XCTAssertTrue(by.buttons["按月"].isSelected)
        let total = item("monitor.meter.usage.total", in: app)
        waitUntil(total, "label == '合计 111.381 kWh'", "按月看整个窗口的合计", timeout: 8)
        XCTAssertTrue(app.staticTexts["最近 12 个月"].exists, "按月没有月份可翻，写明范围")
        XCTAssertFalse(app.buttons["上一个月"].exists)
        XCTAssertFalse(app.buttons["下一个月"].exists)
        XCTAssertTrue(item("monitor.meter.usage.chart", in: app).label.contains("最近 12 个月每月的用电量"))
        attachScreenshot("monitor-usage-month-light-standard")

        tapWhenSettled(by.buttons["按日"])
        waitUntil(total, "label == '合计 3.672 kWh'", "回到按日", timeout: 8)
        XCTAssertTrue(app.buttons["上一个月"].exists)
    }

    @MainActor
    func testTappingAUsageBarShowsThatDay() {
        let app = launch(.light, .standard)
        openSection("monitor.meter", waitingFor: "monitor.meter.tile.power", in: app)
        let chart = item("monitor.meter.usage.chart", in: app)
        reveal(chart, in: app)
        XCTAssertFalse(item("monitor.meter.usage.selection", in: app).exists, "没点之前不写")

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        let selection = item("monitor.meter.usage.selection", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 6), "点一根柱子，标题旁写出它的日期与读数")
        XCTAssertTrue(selection.label.contains("12 月"), selection.label)
        XCTAssertTrue(selection.label.contains("kWh") || selection.label.contains("—"), selection.label)
        attachScreenshot("monitor-usage-selected-light-standard")

        spot.tap()
        waitUntilGone(selection, "再点同一根取消")
    }

    @MainActor
    func testMeterWithoutAReceiverExplainsHowToStart() {
        let app = launch(.light, .standard, scenario: "no-meter")
        openSection("monitor.meter", waitingFor: "monitor.meter.note", in: app)
        let note = item("monitor.meter.note", in: app)
        XCTAssertTrue(note.label.contains("还没有开启接收"), "平静地说怎么打开（\(note.label)）")
        XCTAssertTrue(note.label.contains("系统管理"))
        XCTAssertTrue(item("monitor.meter.tile.power", in: app).label.contains("—"), "没有读数写破折号")
        XCTAssertFalse(item("monitor.meter.failure", in: app).exists, "没开接收口不是失败")
        attachScreenshot("monitor-meter-off-light-standard")

        let empty = item("monitor.meter.power.empty", in: app)
        reveal(empty, in: app)
        XCTAssertTrue(empty.exists, "没有功率点时写暂无数据")
        let usageEmpty = item("monitor.meter.usage.empty", in: app)
        reveal(usageEmpty, in: app)
        XCTAssertTrue(usageEmpty.exists)
        XCTAssertEqual(item("monitor.meter.usage.total", in: app).label, "合计 0.000 kWh")
        attachScreenshot("monitor-meter-off-light-standard-usage")
    }

    @MainActor
    func testMeterDark() {
        let app = launch(.dark, .standard)
        openSection("monitor.meter", waitingFor: "monitor.meter.tile.power", in: app)
        attachScreenshot("monitor-meter-dark-standard")
        reveal(item("monitor.meter.power.chart", in: app), in: app)
        attachScreenshot("monitor-meter-dark-standard-power")
        reveal(item("monitor.meter.usage.chart", in: app), in: app)
        attachScreenshot("monitor-meter-dark-standard-usage")
    }

    @MainActor
    func testMeterAccessibilityXL() {
        let app = launch(.light, .xl)
        openSection("monitor.meter", waitingFor: "monitor.meter.tile.power", in: app)
        attachScreenshot("monitor-meter-light-xl")
        reveal(item("monitor.meter.power.chart", in: app), in: app)
        attachScreenshot("monitor-meter-light-xl-power")
        XCTAssertTrue(item("monitor.meter.usage.by", in: app).exists, "大字号下口径选择换成菜单，仍然在")
        reveal(item("monitor.meter.usage.by", in: app), in: app)
        attachScreenshot("monitor-meter-light-xl-usage")
        reveal(item("monitor.meter.usage.chart", in: app), in: app)
        attachScreenshot("monitor-meter-light-xl-usage-chart")
    }

    // MARK: 读不到

    @MainActor
    func testWarmingUpExplainsAndKeepsRetrying() {
        let app = launch(.light, .standard, scenario: "warming-up")
        let alert = item("inlineAlert", in: app)
        XCTAssertTrue(alert.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["无法读取服务器指标"].exists, "一次都没读到过，标题写「无法读取」")
        XCTAssertTrue(app.staticTexts["正在采集第一批数据，请稍候，会继续自动重试"].exists, "服务器的原话加上会继续重试")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("monitor.overview", in: app).exists, "没有读数时不摆出四张卡")
        XCTAssertFalse(item("monitor.trends", in: app).exists)
        attachScreenshot("monitor-warming-light-standard")
    }

    @MainActor
    func testWarmingUpDark() {
        let app = launch(.dark, .standard, scenario: "warming-up")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-warming-dark-standard")
    }

    @MainActor
    func testStaleSnapshotWarns() {
        let app = launch(.light, .standard, scenario: "stale")
        let stale = item("monitor.stale", in: app)
        XCTAssertTrue(stale.waitForExistence(timeout: 12))
        XCTAssertTrue(stale.label.contains("42 秒没有采到新数据"), "要写服务器停了多久")
        XCTAssertTrue(item("monitor.cpu.value", in: app).exists, "读数照旧显示，只是提醒可能过期")
        attachScreenshot("monitor-stale-light-standard")
    }

    @MainActor
    func testStaleSnapshotDark() {
        let app = launch(.dark, .standard, scenario: "stale")
        XCTAssertTrue(item("monitor.stale", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-stale-dark-standard")
    }

    // MARK: 电源

    /// openPower 把页面滑到电源一块：它在页面最底下。两个按钮按文字在这一块里找：确认前后的标题不同，容器上的标识不会盖掉按钮自己的标签。
    @MainActor
    private func openPower(_ app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let card = item("monitor.power", in: app)
        reveal(card, in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "页面最底下要有电源一块")
        return card
    }

    @MainActor
    func testPowerCardExplainsTheConsequences() {
        let app = launch(.light, .standard)
        let card = openPower(app)
        XCTAssertTrue(has("服务器重新启动，页面会断线一两分钟", in: card), "说明重启的后果")
        XCTAssertTrue(has("要有人到机器旁按电源键才能再开机", in: card), "说明关机的后果")
        XCTAssertTrue(card.buttons["重启"].exists)
        XCTAssertTrue(card.buttons["关机"].exists)
        XCTAssertFalse(card.buttons["取消"].exists, "没点之前不在确认态")
        attachScreenshot("monitor-power-light-standard")
    }

    @MainActor
    func testRebootAsksFirstThenSends() {
        let app = launch(.light, .standard)
        let card = openPower(app)
        tapWhenSettled(card.buttons["重启"])
        XCTAssertTrue(card.buttons["确认重启"].waitForExistence(timeout: 5), "第一次点击只是进入确认态")
        XCTAssertTrue(card.buttons["取消"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "还没确认，不发请求")
        attachScreenshot("monitor-power-armed-light-standard")

        tapWhenSettled(card.buttons["确认重启"])
        XCTAssertTrue(waitForToast("success", containing: "已发出重启请求，服务器马上开始重启", in: app))
        XCTAssertTrue(card.buttons["重启"].waitForExistence(timeout: 5), "发完之后复原")
        XCTAssertFalse(card.buttons["确认重启"].exists)
        XCTAssertFalse(item("toast.error", in: app).exists)
        attachScreenshot("monitor-power-sent-light-standard")
    }

    @MainActor
    func testPoweringOffAsksFirstThenSends() {
        let app = launch(.light, .standard)
        let card = openPower(app)
        tapWhenSettled(card.buttons["关机"])
        XCTAssertTrue(card.buttons["确认关机"].waitForExistence(timeout: 5), "第一次点击只是进入确认态")
        XCTAssertFalse(item("toast.success", in: app).exists, "还没确认，不发请求")

        tapWhenSettled(card.buttons["确认关机"])
        XCTAssertTrue(waitForToast("success", containing: "已发出关机请求，服务器马上关机", in: app))
        XCTAssertTrue(card.buttons["关机"].waitForExistence(timeout: 5), "发完之后复原")
        XCTAssertFalse(card.buttons["确认关机"].exists)
    }

    @MainActor
    func testCancelingPutsTheButtonBack() {
        let app = launch(.light, .standard)
        let card = openPower(app)
        tapWhenSettled(card.buttons["重启"])
        XCTAssertTrue(card.buttons["确认重启"].waitForExistence(timeout: 5))

        tapWhenSettled(card.buttons["取消"])
        XCTAssertTrue(card.buttons["重启"].waitForExistence(timeout: 5), "取消后复原")
        XCTAssertFalse(card.buttons["确认重启"].exists)
        XCTAssertFalse(card.buttons["取消"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "取消了就没有发过请求")
        XCTAssertFalse(item("toast.error", in: app).exists)
    }

    @MainActor
    func testAskingForOneDropsTheOther() {
        let app = launch(.light, .standard)
        let card = openPower(app)
        tapWhenSettled(card.buttons["重启"])
        XCTAssertTrue(card.buttons["确认重启"].waitForExistence(timeout: 5))

        tapWhenSettled(card.buttons["关机"])
        XCTAssertTrue(card.buttons["确认关机"].waitForExistence(timeout: 5), "改问关机")
        XCTAssertTrue(card.buttons["重启"].waitForExistence(timeout: 5), "重启那一项复原，同一时刻只问一个")
        XCTAssertFalse(card.buttons["确认重启"].exists)
        XCTAssertEqual(card.buttons.matching(NSPredicate(format: "label == %@", "取消")).count, 1, "只有一个「取消」")
        XCTAssertFalse(item("toast.success", in: app).exists, "改问不是确认，不发请求")
    }

    @MainActor
    func testRefusedPowerRequestShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "power-refused")
        let card = openPower(app)
        tapWhenSettled(card.buttons["重启"])
        tapWhenSettled(card.buttons["确认重启"])
        XCTAssertTrue(
            waitForToast("error", containing: "服务器上还没有装好重启与关机的辅助服务", in: app), "被拒绝的原话要弹出来")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
        XCTAssertTrue(card.buttons["重启"].waitForExistence(timeout: 5), "被拒绝之后也复原，可以再试")
        attachScreenshot("monitor-power-refused-light-standard")
    }

    @MainActor
    func testPowerIsStillThereWhenTheMetricsCannotBeRead() {
        let app = launch(.light, .standard, scenario: "warming-up")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        let card = item("monitor.power", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 10), "读不到指标时也要能重启：服务器出了毛病，正是最想重启它的时候")
        XCTAssertTrue(card.buttons["重启"].exists)
        XCTAssertTrue(card.buttons["关机"].exists)
        attachScreenshot("monitor-power-warming-light-standard")
    }

    @MainActor
    func testPowerDark() {
        let app = launch(.dark, .standard)
        let card = openPower(app)
        tapWhenSettled(card.buttons["重启"])
        XCTAssertTrue(card.buttons["确认重启"].waitForExistence(timeout: 5))
        attachScreenshot("monitor-power-dark-standard")
    }

    @MainActor
    func testPowerAccessibilityXL() {
        let app = launch(.light, .xl)
        let card = openPower(app)
        attachScreenshot("monitor-power-light-xl")
        tapWhenSettled(card.buttons["重启"])
        XCTAssertTrue(card.buttons["确认重启"].waitForExistence(timeout: 5))
        attachScreenshot("monitor-power-armed-light-xl")
    }

    // MARK: 手势

    /// 页面上一连五张图，手指落在图上的机会很多：从图上起手的拖动必须能滚动页面，慢慢拖也一样。
    /// 图上的拖动类手势（系统的图表选择、长按之后拖动）都会把它抢走，页面纹丝不动，所以图上只认点一下。
    @MainActor
    func testDraggingSlowlyFromAChartStillScrollsThePage() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.trend.memory.chart", in: app)
        reveal(chart, in: app)
        let before = chart.frame.midY

        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: -1.2))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        Thread.sleep(forTimeInterval: 1)
        let after = chart.frame.midY
        XCTAssertGreaterThan(before - after, 50, "从图上慢速上拖，页面要跟着滚动（\(before) → \(after)）")
        attachScreenshot("monitor-drag-from-chart-light-standard")
    }

    @MainActor
    func testTappingAChartShowsThatMomentsReadings() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.trend.cpu.chart", in: app)
        let legend = item("monitor.trend.cpu.cpu", in: app)
        reveal(chart, in: app)
        let latest = legend.label
        XCTAssertTrue(latest.contains("总使用率"))

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        waitUntil(legend, "label != '\(latest)'", "点一下图，图例要换成那一格的读数", timeout: 6)
        XCTAssertTrue(legend.label.contains("总使用率"), "换的是读数，名字不变")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("monitor-chart-selected-light-standard")

        spot.tap()
        waitUntil(legend, "label == '\(latest)'", "再点同一处取消，图例回到最新读数", timeout: 6)
    }

    @MainActor
    func testFlickingFromAChartScrollsThePage() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.trend.network.chart", in: app)
        reveal(chart, in: app)
        let before = chart.frame.midY
        chart.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(before - chart.frame.midY, 50, "从图上快速上滑，页面要跟着滚动")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("monitor", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// openSection 把页面滑到一个折叠节的标题、点开它，并等展开后的第一个元素出现。
    @MainActor
    private func openSection(_ identifier: String, waitingFor first: String, in app: XCUIApplication) {
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["\(identifier).toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开", "点开之后标题要写已展开")
        XCTAssertTrue(item(first, in: app).waitForExistence(timeout: 10), "展开后要出现 \(first)")
    }

    /// reveal 把页面滑到元素停在屏幕偏上的位置：这一页很长，概览、五张图、明细与进程要滑好几屏；
    /// 偏上是为了展开之后下面的内容也在屏幕里。用「按住拖动再停一下」而不是 `swipeUp`：后者带惯性，容易一下滑过头，
    /// 而图这类元素的 `isHittable` 常是 false（手势层盖在上面），所以按 `frame` 判断位置。滑到头了（再拖位置也不变）就停。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 60) {
        guard element.waitForExistence(timeout: 10) else { return }
        let height = app.frame.height
        let target = height * 0.4
        var last = element.frame.midY
        for _ in 0..<swipes {
            let delta = element.frame.midY - target
            if abs(delta) < height * 0.1 { return }
            // 一次最多拖 0.6 屏；元素在目标下面就往上拖。
            let step = min(abs(delta) / height, 0.6)
            let startY = delta > 0 ? 0.8 : 0.2
            let endY = delta > 0 ? 0.8 - step : 0.2 + step
            // 从页面左边的留白里拖：起手不会落在图、输入框这些会接住手势的东西上。
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: startY))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: endY))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
            let now = element.frame.midY
            if abs(now - last) < 1 { return }
            last = now
        }
    }

    /// has 看一个容器里有没有带这段文字的元素：合成后的元素标签是「名称, 数值」，要按包含来找。
    @MainActor
    private func has(_ text: String, in container: XCUIElement) -> Bool {
        container.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists
    }

    /// clear 清空输入框：点进去再按删除键。
    @MainActor
    private func clear(_ field: XCUIElement) {
        guard let text = field.value as? String, !text.isEmpty else { return }
        tapWhenSettled(field)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count))
    }
}
