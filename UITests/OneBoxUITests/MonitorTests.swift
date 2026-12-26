import XCTest

/// 服务器监控界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：切换范围、口径与标签页之后服务器按查询参数回的是对应的那一份，读数不会随时间变化；
/// 所以这里验的是各部分的样子、标签切换、查询有没有按预期发出去，以及读不到时的几种提示。
final class MonitorTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 概览与趋势

    @MainActor
    func testDefaultLight() {
        let app = launch(.light)
        let machine = item("monitor.machine", in: app)
        XCTAssertTrue(machine.waitForExistence(timeout: 12))
        XCTAssertEqual(
            machine.label, "服务器规格：box-demo · 在线 14 天 6 小时 · debian 12.7",
            "状态胶囊写明主机名、在线时长与系统，读屏名字带「服务器规格：」")

        let cpu = item("monitor.card.cpu", in: app)
        XCTAssertTrue(cpu.label.contains("23.4%"))
        XCTAssertTrue(cpu.label.contains("4C / 8T"))
        XCTAssertTrue(cpu.label.contains("正常"))
        XCTAssertTrue(cpu.label.contains("47.3 °C"))
        let memory = item("monitor.card.memory", in: app)
        XCTAssertTrue(memory.label.contains("40.5%"))
        XCTAssertTrue(memory.label.contains("6.5 / 16.0 GB"))
        XCTAssertTrue(memory.label.contains("缓存 3.0 GB"))
        XCTAssertTrue(memory.label.contains("Swap 6.3%"))
        let network = item("monitor.card.network", in: app)
        XCTAssertTrue(network.label.contains("2.5 MB/s"))
        XCTAssertTrue(network.label.contains("320.0 KB/s"))
        XCTAssertTrue(network.label.contains("TCP 87"))
        let disk = item("monitor.card.disk", in: app)
        XCTAssertTrue(disk.label.contains("43.1%"), "磁盘卡看根分区")
        XCTAssertTrue(disk.label.contains("根分区 /"))
        XCTAssertTrue(cpu.isSelected, "默认选中 CPU")
        XCTAssertFalse(item("monitor.stale", in: app).exists, "读数是新的，不提示过期")
        attachScreenshot("monitor-default-light-standard")

        XCTAssertTrue(app.segmentedControls["monitor.metric"].buttons["CPU"].isSelected)
        XCTAssertTrue(app.segmentedControls["monitor.range"].buttons["实时"].isSelected, "默认看实时")
        let chart = item("monitor.trend.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.exists)
        XCTAssertTrue(chart.label.contains("CPU 使用率趋势（最近 5 分钟）"), chart.label)
        let total = item("monitor.trend.cpu.total", in: app)
        XCTAssertTrue(total.label.contains("总计"), "图例旁边要写名字")
        XCTAssertTrue(total.label.contains("%"), "图例旁边要写当前读数")
        attachScreenshot("monitor-default-light-trends")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-default-dark-standard")
        reveal(item("monitor.trend.chart", in: app), in: app)
        attachScreenshot("monitor-default-dark-trends")
        reveal(item("monitor.env.summaryCard", in: app), in: app)
        attachScreenshot("monitor-default-dark-environment")
    }

    @MainActor
    func testEveryMetricSwitchesTheSingleTrendChart() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let metric = app.segmentedControls["monitor.metric"]
        reveal(metric, in: app)
        XCTAssertEqual(metric.buttons.allElementsBoundByIndex.map(\.label), ["CPU", "内存", "网络", "磁盘"])

        tapWhenSettled(metric.buttons["内存"])
        XCTAssertTrue(metric.buttons["内存"].isSelected)
        XCTAssertTrue(item("monitor.card.memory", in: app).isSelected, "选中的概览卡跟着描强调色")
        XCTAssertTrue(item("monitor.trend.mem.mem_cache", in: app).label.contains("已用+缓存"))
        XCTAssertTrue(item("monitor.trend.mem.mem", in: app).label.contains("已用"))
        XCTAssertTrue(item("monitor.trend.footer.used", in: app).exists)
        XCTAssertTrue(item("monitor.trend.footer.cache", in: app).exists)
        XCTAssertTrue(item("monitor.trend.footer.free", in: app).exists)
        let swapLabel = app.staticTexts["交换区 (Swap)"]
        XCTAssertTrue(swapLabel.exists)
        let swapValue = item("monitor.trend.footer.swapValue", in: app)
        XCTAssertTrue(swapValue.label.contains("2.0 GB"), swapValue.label)
        XCTAssertLessThanOrEqual(
            max(swapLabel.frame.height, swapValue.frame.height), 22,
            "交换区一行写完、不换行（\(swapLabel.frame) / \(swapValue.frame)）")
        XCTAssertFalse(item("monitor.trend.chart.empty", in: app).exists)
        attachScreenshot("monitor-trend-memory-light-standard")

        tapWhenSettled(metric.buttons["网络"])
        XCTAssertTrue(item("monitor.trend.net.rx", in: app).label.contains("下行"))
        XCTAssertTrue(item("monitor.trend.net.tx", in: app).label.contains("上行"))
        XCTAssertTrue(has("累计下行", in: item("monitor.trend.footer", in: app)))
        XCTAssertTrue(has("TCP 连接 87", in: item("monitor.trend.footer", in: app)))

        tapWhenSettled(metric.buttons["磁盘"])
        XCTAssertTrue(item("monitor.trend.disk.disk_read", in: app).label.contains("读取"))
        XCTAssertTrue(item("monitor.trend.disk.disk_write", in: app).label.contains("写入"))
        XCTAssertTrue(has("分区 /", in: item("monitor.trend.footer", in: app)))

        tapWhenSettled(metric.buttons["CPU"])
        XCTAssertTrue(item("monitor.trend.cpu.total", in: app).label.contains("总计"))
        XCTAssertTrue(item("monitor.trend.cpu.system", in: app).label.contains("内核态"))
        reveal(item("monitor.trend.chart", in: app), in: app)
        attachScreenshot("monitor-trends-light-standard")
    }

    @MainActor
    func testTappingAnOverviewCardSwitchesTheTrend() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let memory = item("monitor.card.memory", in: app)
        tapWhenSettled(memory)
        XCTAssertTrue(memory.isSelected)
        XCTAssertFalse(item("monitor.card.cpu", in: app).isSelected)
        reveal(item("monitor.trend.chart", in: app), in: app)
        XCTAssertTrue(item("monitor.trend.mem.mem", in: app).exists, "趋势换成内存")
    }

    @MainActor
    func testServerSpecsSheetShowsEveryRow() {
        let app = launch(.light)
        let machine = item("monitor.machine", in: app)
        XCTAssertTrue(machine.waitForExistence(timeout: 12))
        tapWhenSettled(machine)
        XCTAssertTrue(app.navigationBars["服务器规格"].waitForExistence(timeout: 5))
        let rows: [(String, String)] = [
            ("hostname", "box-demo"),
            ("os", "debian 12.7"),
            ("kernel", "6.1.0-example"),
            ("cpu", "4 物理核心 / 8 逻辑核心"),
            ("memory", "16.0 GB + 2.0 GB Swap"),
            ("mount", "/ · 457.0 GB（已用 187.0 GB）"),
            ("uptime", "14 天 6 小时"),
        ]
        for (id, value) in rows {
            let row = item("monitor.specs.row.\(id)", in: app)
            XCTAssertTrue(row.exists, "规格弹层里要有 \(id)")
            XCTAssertTrue(row.label.contains(value), "\(id): \(row.label)")
        }
        attachScreenshot("monitor-specs-light-standard")
        tapWhenSettled(app.navigationBars["服务器规格"].buttons["完成"])
        XCTAssertFalse(app.navigationBars["服务器规格"].exists)
    }

    // MARK: 加载中

    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, scenario: "loading")
        let skeletons = app.descendants(matching: .any).matching(identifier: "loadState.loading")
        XCTAssertTrue(skeletons.firstMatch.waitForExistence(timeout: 12))
        XCTAssertGreaterThanOrEqual(skeletons.count, 4, "概览的四张卡各是一块骨架")
        XCTAssertFalse(item("monitor.card.cpu", in: app).exists, "还没读到就没有读数")
        XCTAssertFalse(app.activityIndicators.firstMatch.exists, "加载中不用转圈")
        XCTAssertTrue(item("monitor.power", in: app).exists, "电源不依赖读数，加载时也在")
        attachScreenshot("monitor-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, scenario: "loading")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch
                .waitForExistence(timeout: 12))
        attachScreenshot("monitor-loading-dark-standard")
    }

    // MARK: 时间范围

    @MainActor
    func testRangePickerIsInsideTheTrendCardAndSwitchesTheWindow() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let metric = app.segmentedControls["monitor.metric"]
        let range = app.segmentedControls["monitor.range"]
        let chart = item("monitor.trend.chart", in: app)
        reveal(metric, in: app)
        XCTAssertTrue(range.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(range.frame.minY, metric.frame.maxY, "范围选择在指标切换下面")
        XCTAssertLessThanOrEqual(range.frame.maxY, chart.frame.minY, "也在趋势图上面")
        attachScreenshot("monitor-range-light-standard")

        for (label, window) in [("1h", "最近 1 小时"), ("24h", "最近 24 小时"), ("7d", "最近 7 天"), ("实时", "最近 5 分钟")] {
            reveal(range, in: app)
            tapWhenSettled(range.buttons[label])
            XCTAssertTrue(range.buttons[label].isSelected)
            reveal(chart, in: app)
            waitUntil(chart, "label CONTAINS '\(window)'", "趋势图的描述里要写明现在看的是「\(window)」", timeout: 8)
        }
    }

    @MainActor
    func testWeekRangeShowsItsChart() {
        let app = launch(.light)
        let range = app.segmentedControls["monitor.range"]
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(range.buttons["7d"])
        let chart = item("monitor.trend.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        XCTAssertTrue(chart.label.contains("最近 7 天"))
        attachScreenshot("monitor-range-week-light-standard")
    }

    // MARK: 各核心

    @MainActor
    func testCoresExpandAndCollapse() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.cores.toggle"]
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "已折叠", "各核心默认收起")
        XCTAssertTrue(toggle.label.contains("各核心使用率（8 核）"))
        XCTAssertTrue(toggle.label.contains("平均 23.4%"), "收起时就能看到平均值")
        XCTAssertFalse(item("monitor.cores.list", in: app).exists)

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        let list = item("monitor.cores.list", in: app)
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["C0"].exists)
        XCTAssertTrue(app.staticTexts["C7"].exists, "夹具里有 8 个核心")
        XCTAssertTrue(app.staticTexts["31.2%"].exists)
        let c0 = app.staticTexts["C0"]
        let c1 = app.staticTexts["C1"]
        let c2 = app.staticTexts["C2"]
        XCTAssertEqual(c0.frame.minY, c1.frame.minY, accuracy: 2, "核心两列并排")
        XCTAssertGreaterThan(c1.frame.midX, c0.frame.midX, "C1 在右边一列")
        XCTAssertGreaterThan(c2.frame.minY, c0.frame.maxY, "第三核换到下一行")
        attachScreenshot("monitor-cores-light-standard")

        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已折叠")
        waitUntilGone(list, "收起后核心列表不在")
    }

    @MainActor
    func testCoresDark() {
        let app = launch(.dark)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let toggle = app.buttons["monitor.cores.toggle"]
        reveal(toggle, in: app)
        tapWhenSettled(toggle)
        XCTAssertTrue(item("monitor.cores.list", in: app).waitForExistence(timeout: 5))
        attachScreenshot("monitor-cores-dark-standard")
    }

    // MARK: 环境与能耗

    @MainActor
    func testEnvironmentSummaryAndPowerTab() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let powerSummary = item("monitor.env.summary.power", in: app)
        reveal(powerSummary, in: app)
        XCTAssertTrue(powerSummary.label.contains("48.2 W"))
        XCTAssertTrue(powerSummary.label.contains("今日 0.512 kWh"))
        let tempSummary = item("monitor.env.summary.temp", in: app)
        XCTAssertTrue(tempSummary.label.contains("31.4 °C"))
        XCTAssertTrue(tempSummary.label.contains("传感器"))
        XCTAssertTrue(tempSummary.label.contains("刚刚"))
        XCTAssertEqual(
            tempSummary.frame.midX, item("monitor.env.summaryCard", in: app).frame.midX, accuracy: 2, "摘要中格居中")
        let humiditySummary = item("monitor.env.summary.humidity", in: app)
        XCTAssertTrue(humiditySummary.label.contains("45.2%"))
        XCTAssertTrue(humiditySummary.label.contains("正常范围"))
        XCTAssertFalse(item("monitor.case.note", in: app).exists, "传感器正常时没有状态说明")
        XCTAssertFalse(item("monitor.meter.note", in: app).exists)
        XCTAssertFalse(item("monitor.case.failure", in: app).exists)
        XCTAssertFalse(item("monitor.meter.failure", in: app).exists)

        let tabs = app.segmentedControls["monitor.env.tab"]
        reveal(tabs, in: app)
        XCTAssertEqual(tabs.buttons.allElementsBoundByIndex.map(\.label), ["功率 (12h)", "用电统计", "机箱温湿度"])
        XCTAssertTrue(tabs.buttons["功率 (12h)"].isSelected, "默认看功率")
        let live = item("monitor.env.power.live", in: app)
        let peak = item("monitor.env.power.peak", in: app)
        XCTAssertTrue(live.label.contains("实时功率"))
        XCTAssertTrue(live.label.contains("48.2 W"))
        XCTAssertTrue(peak.label.contains("峰值 86.2 W"))
        let chart = item("monitor.env.power.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.exists)
        XCTAssertTrue(chart.label.contains("功率趋势"))
        XCTAssertFalse(item("monitor.env.power.chart.empty", in: app).exists, "夹具里有数据")
        XCTAssertEqual(item("monitor.env.power.electrical", in: app).label, "电压 226.1 V · 电流 0.215 A")
        let month = item("monitor.env.power.month", in: app)
        XCTAssertEqual(month.label, "本月 3.672 kWh")
        XCTAssertLessThan(live.frame.maxX, peak.frame.minX, "实时功率在左、峰值在右")
        XCTAssertEqual(peak.frame.midY, live.frame.midY, accuracy: 4, "峰值与实时功率同一行")
        XCTAssertEqual(peak.frame.maxX, month.frame.maxX, accuracy: 2, "峰值右缘与本月右缘对齐")
        attachScreenshot("monitor-environment-light-standard")
    }

    @MainActor
    func testPowerChartTapShowsThatMomentsReading() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.env.power.chart", in: app)
        let legend = item("monitor.env.power.live", in: app)
        reveal(chart, in: app)
        let latest = legend.label
        XCTAssertTrue(latest.contains("48.2 W"))

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        waitUntil(legend, "label != '\(latest)'", "点一下功率图，图例要换成那一格的读数", timeout: 6)
        attachScreenshot("monitor-power-selected-light-standard")

        spot.tap()
        waitUntil(legend, "label == '\(latest)'", "再点同一处取消，图例回到最新读数", timeout: 6)
    }

    @MainActor
    func testUsageByDayShowsTheCurrentMonth() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("用电统计", in: app)
        let chart = item("monitor.env.energy.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        XCTAssertTrue(app.segmentedControls["monitor.env.energy.by"].buttons["按日"].isSelected, "默认按日")
        XCTAssertEqual(item("monitor.env.energy.month", in: app).label, "2026 年 12 月")
        XCTAssertEqual(item("monitor.env.energy.total", in: app).label, "合计 3.672 kWh", "合计是柱子的和")
        XCTAssertEqual(item("monitor.env.energy.caption", in: app).label, "2026 年 12 月 合计用电")
        XCTAssertTrue(app.buttons["monitor.env.energy.prev"].isEnabled)
        XCTAssertFalse(app.buttons["monitor.env.energy.next"].isEnabled, "已经是最新的一个月，不能再往后翻")
        XCTAssertTrue(
            chart.label.contains("2026 年 12 月每天的用电量，合计 3.672 kWh"), "整张图读作一句话（\(chart.label)）")
        let by = app.segmentedControls["monitor.env.energy.by"]
        let prev = app.buttons["monitor.env.energy.prev"]
        let month = item("monitor.env.energy.month", in: app)
        let total = item("monitor.env.energy.total", in: app)
        XCTAssertTrue(by.frame.minY < prev.frame.maxY && by.frame.maxY > prev.frame.minY, "按日时口径切换与日期切换同一行")
        XCTAssertLessThan(prev.frame.maxX, by.frame.minX, "日期切换在左、口径切换在右")
        XCTAssertEqual(by.frame.midY, month.frame.midY, accuracy: 8, "同一行的控件大致垂直居中")
        XCTAssertEqual(by.frame.maxX, total.frame.maxX, accuracy: 2, "右上角按钮与页脚合计右缘对齐")
        attachScreenshot("monitor-usage-day-light-standard")
    }

    @MainActor
    func testUsageStepsBackAMonthAndForwardAgain() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("用电统计", in: app)
        reveal(item("monitor.env.energy.chart", in: app), in: app)
        tapWhenSettled(app.buttons["monitor.env.energy.prev"])
        let month = item("monitor.env.energy.month", in: app)
        waitUntil(month, "label == '2026 年 11 月'", "翻到上一个月，标题写明是哪个月", timeout: 8)
        waitUntil(
            item("monitor.env.energy.total", in: app), "label == '合计 14.096 kWh'", "合计换成十一月的", timeout: 8)
        XCTAssertTrue(app.buttons["monitor.env.energy.next"].isEnabled, "往回翻之后可以再往前")
        attachScreenshot("monitor-usage-previous-light-standard")

        tapWhenSettled(app.buttons["monitor.env.energy.next"])
        waitUntil(month, "label == '2026 年 12 月'", "翻回当月", timeout: 8)
        waitUntil(
            item("monitor.env.energy.total", in: app), "label == '合计 3.672 kWh'", "合计换回十二月的", timeout: 8)
        XCTAssertFalse(app.buttons["monitor.env.energy.next"].isEnabled)
    }

    @MainActor
    func testUsageByMonthShowsTheWholeWindow() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("用电统计", in: app)
        let by = app.segmentedControls["monitor.env.energy.by"]
        reveal(by, in: app)
        tapWhenSettled(by.buttons["按月"])
        XCTAssertTrue(by.buttons["按月"].isSelected)
        let total = item("monitor.env.energy.total", in: app)
        waitUntil(total, "label == '合计 111.381 kWh'", "按月看整个窗口的合计", timeout: 8)
        XCTAssertTrue(item("monitor.env.energy.window", in: app).exists, "按月没有月份可翻，写明范围")
        XCTAssertFalse(app.buttons["monitor.env.energy.prev"].exists)
        XCTAssertFalse(app.buttons["monitor.env.energy.next"].exists)
        XCTAssertEqual(item("monitor.env.energy.caption", in: app).label, "最近 12 个月合计用电")
        XCTAssertTrue(item("monitor.env.energy.chart", in: app).label.contains("最近 12 个月每月的用电量"))
        let window = item("monitor.env.energy.window", in: app)
        XCTAssertTrue(by.frame.minY < window.frame.maxY && by.frame.maxY > window.frame.minY, "按月时也在同一行")
        XCTAssertEqual(by.frame.maxX, total.frame.maxX, accuracy: 2, "按月时口径切换与合计右缘对齐")
        attachScreenshot("monitor-usage-month-light-standard")

        tapWhenSettled(by.buttons["按日"])
        waitUntil(total, "label == '合计 3.672 kWh'", "回到按日", timeout: 8)
        XCTAssertTrue(app.buttons["monitor.env.energy.prev"].exists)
    }

    @MainActor
    func testTappingAUsageBarShowsThatDay() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("用电统计", in: app)
        let chart = item("monitor.env.energy.chart", in: app)
        reveal(chart, in: app)
        XCTAssertFalse(item("monitor.env.energy.selection", in: app).exists, "没点之前不写")

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        let selection = item("monitor.env.energy.selection", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 6), "点一根柱子，写出它的日期与读数")
        XCTAssertTrue(selection.label.contains("12 月"), selection.label)
        XCTAssertTrue(selection.label.contains("kWh") || selection.label.contains("—"), selection.label)
        attachScreenshot("monitor-usage-selected-light-standard")

        spot.tap()
        waitUntilGone(selection, "再点同一根取消")
    }

    @MainActor
    func testTempTabShowsBothCurvesAndSwitchesRange() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("机箱温湿度", in: app)
        let temperature = item("monitor.env.temp.temperature.value", in: app)
        let humidity = item("monitor.env.temp.humidity.value", in: app)
        XCTAssertTrue(temperature.waitForExistence(timeout: 10))
        XCTAssertTrue(temperature.label.contains("温度"))
        XCTAssertTrue(temperature.label.contains("31.4 °C"), "图例旁写最新温度")
        XCTAssertTrue(humidity.label.contains("湿度"))
        XCTAssertTrue(humidity.label.contains("45.2%"))
        let range = app.segmentedControls["monitor.env.temp.range"]
        reveal(range, in: app)
        XCTAssertEqual(range.buttons.allElementsBoundByIndex.map(\.label), ["24 小时", "3 天"])
        XCTAssertTrue(range.buttons["24 小时"].isSelected, "默认看最近 24 小时")
        let chart = item("monitor.env.temp.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.exists)
        XCTAssertFalse(item("monitor.env.temp.chart.empty", in: app).exists, "夹具里有数据，不该写暂无数据")
        let footer = item("monitor.env.temp.footer", in: app)
        XCTAssertTrue(footer.label.contains("机箱内温湿度传感器"))
        XCTAssertTrue(footer.label.contains("左轴温度 · 右轴湿度"))
        XCTAssertLessThan(temperature.frame.maxX, range.frame.minX, "图例在左、范围切换在右")
        XCTAssertEqual(range.frame.maxX, footer.frame.maxX, accuracy: 2, "范围切换与页脚右缘对齐")
        let rangeTop = range.frame.minY
        let chartTop = chart.frame.minY
        let footerTop = footer.frame.minY
        attachScreenshot("monitor-temp-light-standard")

        tapWhenSettled(range.buttons["3 天"])
        XCTAssertTrue(range.buttons["3 天"].isSelected)
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertEqual(range.frame.minY, rangeTop, accuracy: 1.5, "切到 3 天时范围切换不上下跳")
        XCTAssertEqual(chart.frame.minY, chartTop, accuracy: 1.5, "切到 3 天时图位不上下跳")
        XCTAssertEqual(footer.frame.minY, footerTop, accuracy: 1.5, "切到 3 天时页脚不上下跳")
        attachScreenshot("monitor-temp-3d-light-standard")

        tapWhenSettled(range.buttons["24 小时"])
        XCTAssertTrue(range.buttons["24 小时"].isSelected)
    }

    @MainActor
    func testCaseReadFailureIsAGentleWarningAndKeepsLayoutAcrossRangeSwitch() {
        let app = launch(.light, scenario: "case-error")
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let temperature = item("monitor.env.summary.temp", in: app)
        reveal(temperature, in: app)
        XCTAssertTrue(temperature.label.contains("31.4 °C"), temperature.label)
        let note = item("monitor.case.note", in: app)
        XCTAssertTrue(note.exists)
        XCTAssertTrue(note.label.contains("读取超时：传感器没有及时回答"), note.label)
        XCTAssertFalse(note.label.contains("最后一次读数"), "摘要里已经写着读数多久以前，说明不再重复（\(note.label)）")

        openTab("机箱温湿度", in: app)
        let range = app.segmentedControls["monitor.env.temp.range"]
        let chart = item("monitor.env.temp.chart", in: app)
        let footer = item("monitor.env.temp.footer", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        let rangeTop = range.frame.minY
        let chartTop = chart.frame.minY
        let footerTop = footer.frame.minY
        attachScreenshot("monitor-temp-warning-light-standard")

        tapWhenSettled(range.buttons["3 天"])
        XCTAssertTrue(range.buttons["3 天"].isSelected)
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertTrue(note.exists, "换范围时传感器说明不消失")
        XCTAssertTrue(note.label.contains("读取超时：传感器没有及时回答"), note.label)
        XCTAssertEqual(range.frame.minY, rangeTop, accuracy: 1.5, "换范围时说明不消失、卡片不上下跳")
        XCTAssertEqual(chart.frame.minY, chartTop, accuracy: 1.5)
        XCTAssertEqual(footer.frame.minY, footerTop, accuracy: 1.5)
        attachScreenshot("monitor-temp-warning-3d-light-standard")
    }

    @MainActor
    func testTappingTheTempChartShowsThatMomentsReadings() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("机箱温湿度", in: app)
        let chart = item("monitor.env.temp.chart", in: app)
        let temperature = item("monitor.env.temp.temperature.value", in: app)
        reveal(chart, in: app)
        let latest = temperature.label
        XCTAssertTrue(latest.contains("31.4 °C"))

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        waitUntil(temperature, "label != '\(latest)'", "点一下机箱的图，图例要换成那一格的读数", timeout: 6)
        XCTAssertTrue(temperature.label.contains("温度"), "换的是读数，名字不变")
        attachScreenshot("monitor-temp-selected-light-standard")

        spot.tap()
        waitUntil(temperature, "label == '\(latest)'", "再点同一处取消，图例回到最新读数", timeout: 6)
    }

    @MainActor
    func testCaseWithoutASensorSaysSoCalmly() {
        let app = launch(.light, scenario: "no-case-sensor")
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let temperature = item("monitor.env.summary.temp", in: app)
        reveal(temperature, in: app)
        XCTAssertTrue(temperature.label.contains("—"))
        XCTAssertTrue(temperature.label.contains("传感器"))
        let note = item("monitor.case.note", in: app)
        XCTAssertTrue(note.exists)
        XCTAssertTrue(note.label.contains("没有找到 CP2112"), "用服务器自己的话说（\(note.label)）")
        XCTAssertFalse(item("monitor.case.failure", in: app).exists, "没插传感器是出厂的样子，不是失败")
        openTab("机箱温湿度", in: app)
        let empty = item("monitor.env.temp.chart.empty", in: app)
        reveal(empty, in: app)
        XCTAssertTrue(empty.exists, "一个点都没有时写暂无数据，而不是画一张空图")
        XCTAssertFalse(item("monitor.env.temp.chart", in: app).exists)
        attachScreenshot("monitor-temp-absent-light-standard")
    }

    @MainActor
    func testTempDark() {
        let app = launch(.dark)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        openTab("机箱温湿度", in: app)
        reveal(item("monitor.env.temp.chart", in: app), in: app)
        attachScreenshot("monitor-temp-dark-standard")
    }

    @MainActor
    func testMeterWithoutAReceiverExplainsHowToStart() {
        let app = launch(.light, scenario: "no-meter")
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let powerSummary = item("monitor.env.summary.power", in: app)
        reveal(powerSummary, in: app)
        XCTAssertTrue(powerSummary.label.contains("—"), "没有读数写破折号")
        XCTAssertTrue(powerSummary.label.contains("今日 0.000 kWh"))
        let note = item("monitor.meter.note", in: app)
        XCTAssertTrue(note.exists)
        XCTAssertTrue(note.label.contains("还没有开启接收"), "平静地说怎么打开（\(note.label)）")
        XCTAssertTrue(note.label.contains("系统管理"))
        XCTAssertFalse(item("monitor.meter.failure", in: app).exists, "没开接收口不是失败")
        let powerEmpty = item("monitor.env.power.chart.empty", in: app)
        reveal(powerEmpty, in: app)
        XCTAssertTrue(powerEmpty.exists, "没有功率点时写暂无数据")
        XCTAssertEqual(item("monitor.env.power.peak", in: app).label, "峰值 —")
        XCTAssertEqual(item("monitor.env.power.electrical", in: app).label, "—")
        attachScreenshot("monitor-meter-off-light-standard")

        openTab("用电统计", in: app)
        let usageEmpty = item("monitor.env.energy.chart.empty", in: app)
        reveal(usageEmpty, in: app)
        XCTAssertTrue(usageEmpty.exists)
        XCTAssertEqual(item("monitor.env.energy.total", in: app).label, "合计 0.000 kWh")
        attachScreenshot("monitor-meter-off-light-standard-usage")
    }

    @MainActor
    func testEnvironmentDark() {
        let app = launch(.dark)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        reveal(item("monitor.env.summaryCard", in: app), in: app)
        attachScreenshot("monitor-environment-dark-standard")
        reveal(item("monitor.env.power.chart", in: app), in: app)
        attachScreenshot("monitor-environment-dark-standard-power")
        openTab("用电统计", in: app)
        reveal(item("monitor.env.energy.chart", in: app), in: app)
        attachScreenshot("monitor-environment-dark-standard-usage")
    }

    // MARK: 读不到

    @MainActor
    func testWarmingUpExplainsAndKeepsRetrying() {
        let app = launch(.light, scenario: "warming-up")
        let alert = item("inlineAlert", in: app)
        XCTAssertTrue(alert.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["无法读取服务器指标"].exists, "一次都没读到过，标题写「无法读取」")
        XCTAssertTrue(app.staticTexts["正在采集第一批数据，请稍候，会继续自动重试"].exists, "服务器的原话加上会继续重试")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("monitor.overview", in: app).exists, "没有读数时不摆出四张卡")
        XCTAssertFalse(item("monitor.trends", in: app).exists)
        XCTAssertFalse(item("monitor.environment", in: app).exists)
        attachScreenshot("monitor-warming-light-standard")
    }

    @MainActor
    func testWarmingUpDark() {
        let app = launch(.dark, scenario: "warming-up")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-warming-dark-standard")
    }

    @MainActor
    func testStaleSnapshotWarns() {
        let app = launch(.light, scenario: "stale")
        let stale = item("monitor.stale", in: app)
        XCTAssertTrue(stale.waitForExistence(timeout: 12))
        XCTAssertTrue(stale.label.contains("42 秒没有采到新数据"), "要写服务器停了多久")
        XCTAssertTrue(item("monitor.card.cpu", in: app).exists, "读数照旧显示，只是提醒可能过期")
        attachScreenshot("monitor-stale-light-standard")
    }

    @MainActor
    func testStaleSnapshotDark() {
        let app = launch(.dark, scenario: "stale")
        XCTAssertTrue(item("monitor.stale", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-stale-dark-standard")
    }

    // MARK: 电源

    /// powerMenu 等导航栏右侧的电源按钮出现。`needsReading` 为假时不等状态胶囊：读不到指标的场景里它不会出现，电源却照常在。
    @MainActor
    private func powerMenu(in app: XCUIApplication, needsReading: Bool = true) -> XCUIElement {
        if needsReading { XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12)) }
        let button = app.navigationBars.firstMatch.buttons["monitor.power"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "导航栏右侧要有电源")
        return button
    }

    @MainActor
    private func openPowerMenu(_ app: XCUIApplication) {
        tapWhenSettled(powerMenu(in: app))
    }

    @MainActor
    private func choosePowerMenuItem(_ id: String, in app: XCUIApplication) {
        let item = item(id, in: app)
        XCTAssertTrue(item.waitForExistence(timeout: 5), "菜单里要有 \(id)")
        tapWhenSettled(item)
    }

    @MainActor
    private func alert(_ app: XCUIApplication) -> XCUIElement {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "选了菜单项会弹系统确认框")
        return alert
    }

    @MainActor
    func testPowerMenuIsOnTheNavigationBar() {
        let app = launch(.light)
        let menu = powerMenu(in: app)
        XCTAssertTrue(menu.isHittable)
        XCTAssertEqual(menu.label, "电源")
        openPowerMenu(app)
        XCTAssertTrue(item("monitor.power.menu.reboot", in: app).exists)
        XCTAssertTrue(item("monitor.power.menu.poweroff", in: app).exists)
        XCTAssertFalse(has("服务器重新启动，页面会断线一两分钟", in: app), "页面上不写后果说明")
        attachScreenshot("monitor-power-menu-light-standard")
    }

    @MainActor
    func testRebootAsksFirstThenSends() {
        let app = launch(.light)
        openPowerMenu(app)
        choosePowerMenuItem("monitor.power.menu.reboot", in: app)
        let box = alert(app)
        XCTAssertTrue(box.staticTexts["重启服务器？"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "还没在弹窗里确认，不发请求")
        attachScreenshot("monitor-power-alert-light-standard")

        tapWhenSettled(box.buttons["取消"])
        XCTAssertFalse(box.exists, "取消后弹窗消失")
        XCTAssertFalse(item("toast.success", in: app).exists, "取消了就没有发过请求")

        openPowerMenu(app)
        choosePowerMenuItem("monitor.power.menu.reboot", in: app)
        tapWhenSettled(alert(app).buttons["重启"])
        XCTAssertTrue(waitForToast("success", containing: "已发出重启请求，服务器马上开始重启", in: app))
        XCTAssertFalse(item("toast.error", in: app).exists)
        attachScreenshot("monitor-power-sent-light-standard")
    }

    @MainActor
    func testPoweringOffAsksFirstThenSends() {
        let app = launch(.light)
        openPowerMenu(app)
        choosePowerMenuItem("monitor.power.menu.poweroff", in: app)
        XCTAssertTrue(alert(app).staticTexts["关机？"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "还没确认，不发请求")

        tapWhenSettled(app.alerts.buttons["关机"])
        XCTAssertTrue(waitForToast("success", containing: "已发出关机请求，服务器马上关机", in: app))
    }

    @MainActor
    func testRefusedPowerRequestShowsTheServersWords() {
        let app = launch(.light, scenario: "power-refused")
        openPowerMenu(app)
        choosePowerMenuItem("monitor.power.menu.reboot", in: app)
        tapWhenSettled(alert(app).buttons["重启"])
        XCTAssertTrue(
            waitForToast("error", containing: "服务器上还没有装好重启与关机的辅助服务", in: app), "被拒绝的原话要弹出来")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
        XCTAssertTrue(powerMenu(in: app).exists, "被拒绝之后菜单仍可用，可以再试")
        attachScreenshot("monitor-power-refused-light-standard")
    }

    @MainActor
    func testPowerIsStillThereWhenTheMetricsCannotBeRead() {
        let app = launch(.light, scenario: "warming-up")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        let menu = powerMenu(in: app, needsReading: false)
        XCTAssertTrue(menu.exists, "读不到指标时也要能重启：服务器出了毛病，正是最想重启它的时候")
        tapWhenSettled(menu)
        XCTAssertTrue(item("monitor.power.menu.reboot", in: app).exists)
        XCTAssertTrue(item("monitor.power.menu.poweroff", in: app).exists)
        attachScreenshot("monitor-power-warming-light-standard")
    }

    @MainActor
    func testPowerDark() {
        let app = launch(.dark)
        openPowerMenu(app)
        choosePowerMenuItem("monitor.power.menu.reboot", in: app)
        XCTAssertTrue(alert(app).staticTexts["重启服务器？"].exists)
        attachScreenshot("monitor-power-dark-standard")
    }

    // MARK: 手势

    /// 趋势图占了大半个屏幕：从图上起手的拖动必须能滚动页面，慢慢拖也一样。
    /// 图上的拖动类手势（系统的图表选择、长按之后拖动）都会把它抢走，页面纹丝不动，所以图上只认点一下。
    @MainActor
    func testDraggingSlowlyFromAChartStillScrollsThePage() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.trend.chart", in: app)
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
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.trend.chart", in: app)
        let legend = item("monitor.trend.cpu.total", in: app)
        reveal(chart, in: app)
        let latest = legend.label
        XCTAssertTrue(latest.contains("总计"))

        let spot = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        spot.tap()
        waitUntil(legend, "label != '\(latest)'", "点一下图，图例要换成那一格的读数", timeout: 6)
        XCTAssertTrue(legend.label.contains("总计"), "换的是读数，名字不变")
        Thread.sleep(forTimeInterval: 0.5)
        attachScreenshot("monitor-chart-selected-light-standard")

        spot.tap()
        waitUntil(legend, "label == '\(latest)'", "再点同一处取消，图例回到最新读数", timeout: 6)
    }

    @MainActor
    func testFlickingFromAChartScrollsThePage() {
        let app = launch(.light)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let chart = item("monitor.trend.chart", in: app)
        reveal(chart, in: app)
        let before = chart.frame.midY
        chart.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertGreaterThan(before - chart.frame.midY, 50, "从图上快速上滑，页面要跟着滚动")
    }

    // MARK: Windows 主机

    @MainActor
    func testWindowsHostShowsStatusOverviewTrendsAndPlug() {
        let app = launch(.light)
        switchToWindows(in: app)
        let pill = item("monitor.machine", in: app)
        XCTAssertTrue(pill.waitForExistence(timeout: 12))
        let macosStatus = item("monitor.macos.status", in: app)
        XCTAssertTrue(macosStatus.waitForExistence(timeout: 12))
        XCTAssertEqual(macosStatus.label, "在线")
        XCTAssertEqual(app.buttons["monitor.macos.start"].label, "启动 macOS")
        XCTAssertEqual(app.buttons["monitor.macos.stop"].label, "关机 macOS")
        XCTAssertEqual(
            pill.label, "Windows 规格：DEV-PC · 在线 7 小时 22 分钟 · Windows 11 Pro 23H2",
            "Windows 状态胶囊写明主机名、在线时长与系统")

        let cpu = item("monitor.card.cpu", in: app)
        XCTAssertTrue(cpu.label.contains("23.4%"))
        XCTAssertTrue(cpu.label.contains("8C / 16T"))
        XCTAssertTrue(cpu.label.contains("正常"))
        XCTAssertFalse(cpu.label.contains("°C"), "Windows 读不到 CPU 温度，不画出温度胶囊")
        let memory = item("monitor.card.memory", in: app)
        XCTAssertTrue(memory.label.contains("37.5%"))
        XCTAssertTrue(memory.label.contains("12.0 / 32.0 GB"))
        XCTAssertTrue(memory.label.contains("缓存 4.0 GB"))
        XCTAssertTrue(memory.label.contains("Swap 12.5%"))
        let disk = item("monitor.card.disk", in: app)
        XCTAssertEqual(disk.label, "磁盘，40.0%，分区 C:，32 IOPS")
        attachScreenshot("monitor-windows-online-light-standard")

        let chart = item("monitor.trend.chart", in: app)
        reveal(chart, in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 8))
        XCTAssertTrue(chart.label.contains("CPU 使用率趋势（最近 5 分钟）"), chart.label)
        attachScreenshot("monitor-windows-trends-light-standard")

        let powerSummary = item("monitor.env.summary.power", in: app)
        reveal(powerSummary, in: app)
        XCTAssertTrue(powerSummary.label.contains("实时功率"))
        XCTAssertTrue(powerSummary.label.contains("62.4 W"))
        XCTAssertTrue(powerSummary.label.contains("今日 0.735 kWh"))
        let todaySummary = item("monitor.env.summary.today", in: app)
        XCTAssertTrue(todaySummary.label.contains("今日用电"))
        XCTAssertTrue(todaySummary.label.contains("0.735 kWh"))
        XCTAssertTrue(todaySummary.label.contains("今日累计"))
        let monthSummary = item("monitor.env.summary.month", in: app)
        XCTAssertTrue(monthSummary.label.contains("本月用电"))
        XCTAssertTrue(monthSummary.label.contains("8.421 kWh"))
        XCTAssertTrue(monthSummary.label.contains("本月累计"))
        XCTAssertFalse(item("monitor.env.summary.temp", in: app).exists, "Windows 没有机箱温度")
        XCTAssertFalse(item("monitor.env.summary.humidity", in: app).exists, "Windows 没有机箱湿度")
        let tabs = app.segmentedControls["monitor.env.tab"]
        reveal(tabs, in: app)
        XCTAssertEqual(tabs.buttons.allElementsBoundByIndex.map(\.label), ["功率 (12h)", "用电统计"])
        let live = item("monitor.env.power.live", in: app)
        let peak = item("monitor.env.power.peak", in: app)
        XCTAssertTrue(live.label.contains("62.4 W"))
        XCTAssertTrue(peak.label.contains("峰值 70.0 W"), peak.label)
        XCTAssertEqual(item("monitor.env.power.month", in: app).label, "本月 8.421 kWh")
        attachScreenshot("monitor-windows-environment-light-standard")

        openTab("用电统计", in: app)
        let energy = item("monitor.env.energy.chart", in: app)
        reveal(energy, in: app)
        XCTAssertTrue(energy.waitForExistence(timeout: 8))
        XCTAssertTrue(energy.label.contains("2026 年 12 月每天的用电量，合计 0.735 kWh"), energy.label)
        XCTAssertEqual(item("monitor.env.energy.total", in: app).label, "合计 0.735 kWh")
        attachScreenshot("monitor-windows-usage-light-standard")
    }

    @MainActor
    func testWindowsHostDark() {
        let app = launch(.dark)
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        attachScreenshot("monitor-windows-online-dark-standard")
        reveal(item("monitor.env.summaryCard", in: app), in: app)
        attachScreenshot("monitor-windows-environment-dark-standard")
    }

    @MainActor
    func testWindowsOfflineShowsLastDataAndKeepsPlugStatistics() {
        let app = launch(.light, scenario: "windows-offline")
        switchToWindows(in: app)
        let pill = item("monitor.machine", in: app)
        XCTAssertTrue(pill.waitForExistence(timeout: 12))
        XCTAssertEqual(pill.label, "Windows 规格：DEV-PC · 离线 · 上次上报 2 分钟 5 秒前")
        let offline = item("monitor.windows.offline", in: app)
        XCTAssertTrue(offline.exists)
        XCTAssertTrue(offline.label.contains("Windows 当前离线"), offline.label)
        XCTAssertTrue(offline.label.contains("2 分钟 5 秒前最后一次上报的数据"), offline.label)
        XCTAssertEqual(item("monitor.macos.status", in: app).label, "Windows 不在线")
        XCTAssertFalse(app.buttons["monitor.macos.start"].isEnabled, "Windows 不在线时不能启动 macOS")
        XCTAssertFalse(app.buttons["monitor.macos.stop"].isEnabled, "Windows 不在线时不能关机 macOS")
        XCTAssertTrue(item("monitor.card.cpu", in: app).exists, "离线时仍保留最后一份读数")
        XCTAssertEqual(item("monitor.windows.lastReading", in: app).label, "最后读数")
        XCTAssertFalse(item("monitor.liveBadge", in: app).exists, "离线时不写实时更新")

        let powerSummary = item("monitor.env.summary.power", in: app)
        reveal(powerSummary, in: app)
        XCTAssertTrue(powerSummary.label.contains("62.4 W"), "插座由插座自己上报，离线时照常显示")
        XCTAssertTrue(app.segmentedControls["monitor.env.tab"].buttons["用电统计"].exists)
        attachScreenshot("monitor-windows-offline-light-standard")
    }

    @MainActor
    func testWindowsNeverReportedShowsGuideAndPlug() {
        let app = launch(.light, scenario: "windows-never")
        switchToWindows(in: app)
        let statusPill = item("monitor.windows.status", in: app)
        XCTAssertTrue(statusPill.waitForExistence(timeout: 12))
        XCTAssertEqual(statusPill.label, "主力机 · 尚未连接")
        let channel = item("monitor.windows.channel", in: app)
        XCTAssertTrue(channel.exists)
        XCTAssertTrue(channel.label.contains("还没有打开 Windows 上报端口"), channel.label)
        XCTAssertTrue(channel.label.contains("系统管理 → Windows 主机"), channel.label)
        let never = item("monitor.windows.never", in: app)
        XCTAssertTrue(never.exists)
        XCTAssertTrue(never.label.contains("还没有收到 Windows 上报"), never.label)
        XCTAssertTrue(never.label.contains("在这台 Windows 上安装并启动 OneBox Windows 程序"), never.label)
        XCTAssertFalse(item("monitor.overview", in: app).exists, "从没上报过时不摆出概览卡")
        XCTAssertFalse(item("monitor.machine", in: app).exists, "没有读数时点不开规格")

        let powerSummary = item("monitor.env.summary.power", in: app)
        reveal(powerSummary, in: app)
        XCTAssertTrue(powerSummary.label.contains("62.4 W"), "Windows 插座的电量仍可查看")
        let tabs = app.segmentedControls["monitor.env.tab"]
        XCTAssertEqual(tabs.buttons.allElementsBoundByIndex.map(\.label), ["功率 (12h)", "用电统计"])
        attachScreenshot("monitor-windows-never-light-standard")
    }

    @MainActor
    func testWindowsSpecsSheetShowsEveryRow() {
        let app = launch(.light)
        switchToWindows(in: app)
        let machine = item("monitor.machine", in: app)
        XCTAssertTrue(machine.waitForExistence(timeout: 12))
        tapWhenSettled(machine)
        XCTAssertTrue(app.navigationBars["Windows 规格"].waitForExistence(timeout: 5))
        let rows: [(String, String)] = [
            ("hostname", "DEV-PC"),
            ("os", "Windows 11 Pro 23H2"),
            ("kernel", "10.0.22631"),
            ("cpu", "8 物理核心 / 16 逻辑核心"),
            ("memory", "32.0 GB + 8.0 GB 虚拟内存"),
            ("mount", "C: · 500.0 GB（已用 200.0 GB）"),
            ("uptime", "7 小时 22 分钟"),
            ("agent", "0.1.0"),
        ]
        for (id, value) in rows {
            let row = item("monitor.specs.row.\(id)", in: app)
            XCTAssertTrue(row.exists, "Windows 规格弹层里要有 \(id)")
            XCTAssertTrue(row.label.contains(value), "\(id): \(row.label)")
        }
        attachScreenshot("monitor-windows-specs-light-standard")
        tapWhenSettled(app.navigationBars["Windows 规格"].buttons["完成"])
        XCTAssertFalse(app.navigationBars["Windows 规格"].exists)
    }

    @MainActor
    func testWindowsPowerSheetAsksBeforeShutdown() {
        let app = launch(.light)
        switchToWindows(in: app)
        let power = windowsPowerButton(in: app)
        XCTAssertEqual(power.label, "Windows 电源操作")
        tapWhenSettled(power)
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].waitForExistence(timeout: 5))
        XCTAssertEqual(item("monitor.windows.power.description", in: app).label, "DEV-PC · 请确认操作")
        XCTAssertTrue(app.buttons["重启 Windows"].exists)
        XCTAssertTrue(app.buttons["睡眠 Windows"].exists)
        XCTAssertTrue(app.buttons["关闭 Windows"].exists)
        XCTAssertFalse(app.buttons["开机 / 唤醒 Windows"].exists)
        attachScreenshot("monitor-windows-power-sheet-light-standard")

        tapWhenSettled(app.buttons["关闭 Windows"])
        let box = alert(app)
        XCTAssertTrue(box.staticTexts["关闭 Windows？"].exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "还没在弹窗里确认，不发请求")
        tapWhenSettled(box.buttons["取消"])
        XCTAssertFalse(box.exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "取消了就没有发过请求")

        tapWhenSettled(app.buttons["关闭 Windows"])
        tapWhenSettled(alert(app).buttons["关闭 Windows"])
        XCTAssertTrue(
            waitForToast("success", containing: "已发出关机请求，Windows 下次上报时会收到并执行", in: app))
        XCTAssertFalse(item("toast.error", in: app).exists)
        XCTAssertTrue(waitForDisappearance(of: app.navigationBars["Windows 电源管理"]), "收下后弹层收起")
        attachScreenshot("monitor-windows-power-sent-light-standard")
    }

    @MainActor
    func testWindowsPowerSleepAsksForConfirmationAndConfirms() {
        let app = launch(.light)
        switchToWindows(in: app)
        tapWhenSettled(windowsPowerButton(in: app))
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].waitForExistence(timeout: 5))
        let sleep = app.buttons["睡眠 Windows"]
        XCTAssertTrue(sleep.exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "打开弹层还没发请求")

        tapWhenSettled(sleep)
        let box = alert(app)
        XCTAssertTrue(box.staticTexts["睡眠 Windows？"].waitForExistence(timeout: 5))
        XCTAssertFalse(item("toast.success", in: app).exists, "还没在系统弹窗里确认，不发请求")
        tapWhenSettled(box.buttons["睡眠 Windows"])
        XCTAssertTrue(
            waitForToast("success", containing: "已发出睡眠请求，Windows 下次上报时会收到并执行", in: app))
        XCTAssertFalse(item("toast.error", in: app).exists)
        XCTAssertTrue(waitForDisappearance(of: app.navigationBars["Windows 电源管理"]), "收下后弹层收起")
        attachScreenshot("monitor-windows-power-sleep-sent-light-standard")
    }

    @MainActor
    func testWindowsMacosManagerShowsOnlineStatusAndStopsAfterConfirmation() {
        let app = launch(.light)
        switchToWindows(in: app)
        let status = item("monitor.macos.status", in: app)
        XCTAssertTrue(status.waitForExistence(timeout: 12))
        XCTAssertEqual(status.label, "在线")
        let start = app.buttons["monitor.macos.start"]
        let stop = app.buttons["monitor.macos.stop"]
        XCTAssertTrue(start.exists)
        XCTAssertTrue(stop.exists)
        XCTAssertTrue(start.isEnabled)
        XCTAssertTrue(stop.isEnabled)
        attachScreenshot("monitor-windows-macos-online-light-standard")

        tapWhenSettled(stop)
        let box = alert(app)
        XCTAssertTrue(box.staticTexts["关机 macOS？"].waitForExistence(timeout: 5))
        XCTAssertFalse(item("toast.success", in: app).exists, "还没确认，不发请求")
        tapWhenSettled(box.buttons["取消"])
        XCTAssertFalse(box.exists)
        XCTAssertFalse(item("toast.success", in: app).exists, "取消了就没有发过请求")

        tapWhenSettled(stop)
        XCTAssertTrue(alert(app).staticTexts["关机 macOS？"].waitForExistence(timeout: 5))
        tapWhenSettled(alert(app).buttons["关机 macOS"])
        XCTAssertTrue(
            waitForToast("success", containing: "已发出关机 macOS 的请求，Windows 下次上报时会收到并执行", in: app))
        XCTAssertFalse(item("toast.error", in: app).exists)
    }

    @MainActor
    func testWindowsMacosOfflineStillAllowsStopAndStartsAfterConfirmation() {
        let app = launch(.light, scenario: "windows-macos-offline")
        switchToWindows(in: app)
        let status = item("monitor.macos.status", in: app)
        XCTAssertTrue(status.waitForExistence(timeout: 12))
        XCTAssertEqual(status.label, "离线")
        let start = app.buttons["monitor.macos.start"]
        let stop = app.buttons["monitor.macos.stop"]
        XCTAssertTrue(start.isEnabled, "虚拟机卡死时 SSH 探测不到，但仍可以从这里关机")
        XCTAssertTrue(stop.isEnabled)
        attachScreenshot("monitor-windows-macos-offline-light-standard")

        tapWhenSettled(stop)
        let stopBox = alert(app)
        XCTAssertTrue(stopBox.staticTexts["关机 macOS？"].waitForExistence(timeout: 5))
        tapWhenSettled(stopBox.buttons["关机 macOS"])
        XCTAssertTrue(
            waitForToast("success", containing: "已发出关机 macOS 的请求，Windows 下次上报时会收到并执行", in: app))

        tapWhenSettled(start)
        let startBox = alert(app)
        XCTAssertTrue(startBox.staticTexts["启动 macOS？"].waitForExistence(timeout: 5))
        tapWhenSettled(startBox.buttons["启动 macOS"])
        XCTAssertTrue(
            waitForToast("success", containing: "已发出启动 macOS 的请求，Windows 下次上报时会收到并执行", in: app))
    }

    @MainActor
    func testWindowsMacosProbingAndPendingStates() {
        let probing = launch(.light, scenario: "windows-macos-probing")
        switchToWindows(in: probing)
        let probingStatus = item("monitor.macos.status", in: probing)
        XCTAssertTrue(probingStatus.waitForExistence(timeout: 12))
        XCTAssertEqual(probingStatus.label, "探测中…")
        XCTAssertTrue(probing.buttons["monitor.macos.start"].isEnabled)

        let pending = launch(.light, scenario: "windows-macos-pending")
        switchToWindows(in: pending)
        let pendingStatus = item("monitor.macos.status", in: pending)
        XCTAssertTrue(pendingStatus.waitForExistence(timeout: 12))
        XCTAssertEqual(pendingStatus.label, "离线")
        let note = item("monitor.macos.pending", in: pending)
        XCTAssertTrue(note.exists)
        XCTAssertTrue(note.label.contains("上一条启动 macOS 的请求还在等待 Windows 接收（最多 30 秒）"), note.label)
        XCTAssertFalse(pending.buttons["monitor.macos.start"].isEnabled)
        XCTAssertFalse(pending.buttons["monitor.macos.stop"].isEnabled)
        attachScreenshot("monitor-windows-macos-pending-light-standard")
    }

    @MainActor
    func testWindowsMacosRefusedShowsTheServersWords() {
        let app = launch(.light, scenario: "windows-macos-refused")
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.macos.status", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(app.buttons["monitor.macos.start"])
        let box = alert(app)
        XCTAssertTrue(box.staticTexts["启动 macOS？"].waitForExistence(timeout: 5))
        tapWhenSettled(box.buttons["启动 macOS"])
        XCTAssertTrue(waitForToast("error", containing: "Windows 不在线，无法管理 macOS", in: app))
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
    }

    @MainActor
    func testWindowsPowerOffersWakeWhenOffline() {
        let app = launch(.light, scenario: "windows-offline")
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(windowsPowerButton(in: app))
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].waitForExistence(timeout: 5))
        XCTAssertEqual(item("monitor.windows.power.description", in: app).label, "DEV-PC · 当前不在线")
        XCTAssertFalse(app.buttons["重启 Windows"].exists)
        XCTAssertFalse(app.buttons["关闭 Windows"].exists)
        let wake = app.buttons["开机 / 唤醒 Windows"]
        XCTAssertTrue(wake.exists)
        XCTAssertTrue(wake.isEnabled)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "网络唤醒包")).firstMatch.exists)
        attachScreenshot("monitor-windows-power-offline-light-standard")

        tapWhenSettled(wake)
        let box = alert(app)
        XCTAssertTrue(box.staticTexts["唤醒 Windows？"].exists)
        tapWhenSettled(box.buttons["开机 / 唤醒 Windows"])
        XCTAssertTrue(
            waitForToast("success", containing: "已发出网络唤醒包，Windows 上线后这里会自动显示在线", in: app))
        XCTAssertTrue(waitForDisappearance(of: app.navigationBars["Windows 电源管理"]))
    }

    @MainActor
    func testWindowsPowerWithoutMACDisablesWake() {
        let app = launch(.light, scenario: "windows-never")
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.windows.status", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(windowsPowerButton(in: app))
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].waitForExistence(timeout: 5))
        XCTAssertEqual(item("monitor.windows.power.description", in: app).label, "主力机 · 当前不在线")
        let noMac = item("monitor.windows.power.noMac", in: app)
        XCTAssertTrue(noMac.exists)
        XCTAssertTrue(noMac.label.contains("MAC 地址"), noMac.label)
        let wake = app.buttons["开机 / 唤醒 Windows"]
        XCTAssertTrue(wake.exists)
        XCTAssertFalse(wake.isEnabled, "没有 MAC 时唤醒按钮禁用")
        attachScreenshot("monitor-windows-power-no-mac-light-standard")
    }

    @MainActor
    func testWindowsPowerPendingShowsNoteAndBlocks() {
        let app = launch(.light, scenario: "windows-pending")
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(windowsPowerButton(in: app))
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].waitForExistence(timeout: 5))
        let pending = item("monitor.windows.power.pending", in: app)
        XCTAssertTrue(pending.exists)
        XCTAssertTrue(pending.label.contains("上一条关机请求还在等待 Windows 接收（最多 30 秒）"), pending.label)
        XCTAssertFalse(app.buttons["重启 Windows"].isEnabled)
        XCTAssertFalse(app.buttons["关闭 Windows"].isEnabled)
        attachScreenshot("monitor-windows-power-pending-light-standard")
    }

    @MainActor
    func testWindowsPowerRefusedShowsTheServersWords() {
        let app = launch(.light, scenario: "windows-power-refused")
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(windowsPowerButton(in: app))
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].waitForExistence(timeout: 5))
        tapWhenSettled(app.buttons["关闭 Windows"])
        tapWhenSettled(alert(app).buttons["关闭 Windows"])
        XCTAssertTrue(waitForToast("error", containing: "Windows 不在线，只能尝试网络唤醒", in: app))
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
        XCTAssertTrue(app.navigationBars["Windows 电源管理"].exists, "被拒绝后弹层留着，可以再试")
    }

    @MainActor
    func testSwitchingBackToLinuxKeepsLinuxAndResumes() {
        let app = launch(.light)
        switchToWindows(in: app)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        let host = app.segmentedControls["monitor.host"]
        tapWhenSettled(host.buttons["Linux · box-demo"])
        XCTAssertTrue(host.buttons["Linux · box-demo"].isSelected)
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(
            item("monitor.machine", in: app).label, "服务器规格：box-demo · 在线 14 天 6 小时 · debian 12.7")
        XCTAssertTrue(app.segmentedControls["monitor.env.tab"].buttons["机箱温湿度"].exists)
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("monitor", appearance, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// switchToWindows 等 Linux 状态读出来之后，把顶部「监控的主机」切到 Windows。
    @MainActor
    private func switchToWindows(in app: XCUIApplication) {
        let host = app.segmentedControls["monitor.host"]
        XCTAssertTrue(host.waitForExistence(timeout: 12), "顶部有主机切换")
        XCTAssertTrue(item("monitor.machine", in: app).waitForExistence(timeout: 12), "先等 Linux 状态读出来")
        tapWhenSettled(host.buttons["Windows · 主力机"])
        XCTAssertTrue(host.buttons["Windows · 主力机"].isSelected)
    }

    /// windowsPowerButton 是切到 Windows 后导航栏右侧的电源入口。
    @MainActor
    private func windowsPowerButton(in app: XCUIApplication) -> XCUIElement {
        let button = app.navigationBars.firstMatch.buttons["monitor.windows.power"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "导航栏右侧要有 Windows 电源")
        return button
    }

    /// openTab 把「环境与能耗」卡片里的标签切到指定的一页。
    @MainActor
    private func openTab(_ label: String, in app: XCUIApplication) {
        let tabs = app.segmentedControls["monitor.env.tab"]
        reveal(tabs, in: app)
        tapWhenSettled(tabs.buttons[label])
        XCTAssertTrue(tabs.buttons[label].isSelected, "切到 \(label)")
    }

    /// reveal 把页面滑到元素停在屏幕偏上的位置：这一页很长，概览、趋势、环境与能耗要滑好几屏；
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
}
