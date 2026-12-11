import XCTest

/// Clash 界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：切换模式、选节点之后重读到的还是原来那份状态，所以「选完之后页面变成什么样」只在单元测试里验；
/// 这里验的是各种状态的样子、点了之后有没有请求出去（提示是请求成功或被拒绝才有的）、详情页推得进也退得回。
final class ClashTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 各种状态的样子

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["已连接"].exists, "在线要写出来，不只靠颜色")
        XCTAssertTrue(item("clash.kernel", in: app).label.contains("v1.19.33"))
        XCTAssertTrue(item("clash.kernel", in: app).label.contains("混合端口 7890"))
        XCTAssertTrue(item("clash.kernel", in: app).label.contains("控制接口 http://127.0.0.1:9090"))
        XCTAssertTrue(app.segmentedControls["clash.mode"].buttons["规则"].isSelected, "夹具里是规则模式")
        XCTAssertEqual(item("clash.stat.connections.value", in: app).label, "12")
        XCTAssertTrue(item("clash.stat.down.value", in: app).exists)
        XCTAssertTrue(item("clash.group.自动故障转移", in: app).exists)
        XCTAssertTrue(item("clash.group.手动/选择 1", in: app).exists)
        XCTAssertTrue(item("clash.group.负载均衡", in: app).exists)
        XCTAssertFalse(item("clash.group.GLOBAL", in: app).exists, "规则模式下不摆出 GLOBAL")
        attachScreenshot("clash-default-light-standard")
        app.swipeUp()
        XCTAssertTrue(item("clash.subscription.line", in: app).exists)
        XCTAssertTrue(item("clash.subscription.line", in: app).label.contains("订阅 12 个节点"))
        attachScreenshot("clash-default-light-scrolled")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        attachScreenshot("clash-default-dark-standard")
        app.swipeUp()
        attachScreenshot("clash-default-dark-scrolled")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("clash.traffic", in: app).exists)
        XCTAssertTrue(item("clash.mode", in: app).exists, "大字号下模式选择换成菜单，仍然在")
        attachScreenshot("clash-default-light-xl")
        app.swipeUp()
        attachScreenshot("clash-default-light-xl-scrolled")
        app.swipeUp()
        attachScreenshot("clash-default-light-xl-scrolled-more")
    }

    @MainActor
    func testGlobalModeShowsOnlyTheGlobalGroup() {
        let app = launch(.light, .standard, scenario: "global-mode")
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.segmentedControls["clash.mode"].buttons["全局"].isSelected)
        XCTAssertTrue(item("clash.group.GLOBAL", in: app).exists)
        XCTAssertFalse(item("clash.group.自动故障转移", in: app).exists, "全局模式下别的组选了也不起作用，不摆出来")
        XCTAssertTrue(
            app.staticTexts["全局模式下只有「GLOBAL」组起作用；切回规则模式后才能管理其他组。"].exists, "要说明为什么只剩一个组")
        attachScreenshot("clash-global-light-standard")
    }

    // MARK: 版式

    /// 第一次读之前是几块骨架卡片，不是一行「正在加载…」。
    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, .standard, scenario: "loading")
        let bars = app.descendants(matching: .any).matching(identifier: "loadState.loading")
        XCTAssertTrue(bars.firstMatch.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(bars.firstMatch.frame.height, 30, "加载中是几行骨架，不是一行字：\(bars.firstMatch.frame)")
        XCTAssertGreaterThanOrEqual(
            bars.firstMatch.frame.width, app.frame.width - 80, "骨架撑满卡片的宽：\(bars.firstMatch.frame)")
        XCTAssertEqual(bars.count, 1, "几块占位只有第一块对读屏可见，「正在加载…」不连读三遍")
        XCTAssertFalse(item("clash.statusCard", in: app).exists, "还没读到就没有状态")
        XCTAssertFalse(app.segmentedControls["clash.mode"].exists, "还没读到就没有可点的控件")
        attachScreenshot("clash-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch.waitForExistence(
                timeout: 12))
        attachScreenshot("clash-loading-dark-standard")
    }

    /// 运行模式的说明是分组下面的脚注（和系统「设置」里一样），不挤在控件上面。
    @MainActor
    func testModeNoteIsAFooterBelowTheControl() {
        let app = launch(.light, .standard)
        let mode = app.segmentedControls["clash.mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 12))
        let note = app.staticTexts["按规则分流：命中规则的流量走对应的代理组，其余走兜底。"]
        XCTAssertTrue(note.exists, "要说明此刻的模式是什么意思")
        XCTAssertGreaterThan(note.frame.minY, mode.frame.maxY, "说明在控件下面：\(note.frame) \(mode.frame)")
    }

    /// 代理组是一个分组里的几行：相邻两行只隔一条发丝线，不再是一张张分开的卡片。
    @MainActor
    func testGroupsAreRowsOfOneCard() {
        let app = launch(.light, .standard)
        let first = item("clash.group.自动故障转移", in: app)
        let second = item("clash.group.手动/选择 1", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        for _ in 0..<4 where !(first.isHittable && second.isHittable) { app.swipeUp() }
        XCTAssertTrue(second.isHittable)
        XCTAssertLessThan(
            second.frame.minY - first.frame.maxY, 2, "相邻两个组贴在一起：\(first.frame) \(second.frame)")
        XCTAssertEqual(first.frame.minX, second.frame.minX, accuracy: 1)
        XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
        XCTAssertGreaterThanOrEqual(first.frame.width, app.frame.width - 40, "行撑满分组容器，只留页面左右的边距")
    }

    @MainActor
    func testNoTrafficSaysSoAndKeepsTheRest() {
        let app = launch(.light, .standard, scenario: "no-traffic")
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("clash.trafficUnavailable", in: app).exists)
        XCTAssertFalse(item("clash.traffic", in: app).exists)
        XCTAssertFalse(item("clash.subscription", in: app).exists, "没有订阅源，订阅那一块不出现")
        XCTAssertTrue(item("clash.group.自动故障转移", in: app).exists, "流量读不到，其余功能不受影响")
        attachScreenshot("clash-no-traffic-light-standard")
    }

    // MARK: 连不上与读失败

    @MainActor
    func testOfflineExplainsAndOffersRetry() {
        let app = launch(.light, .standard, scenario: "offline")
        let alert = item("inlineAlert", in: app)
        XCTAssertTrue(alert.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["连不上 Clash"].exists, "标题要写明原因")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "连不上 Clash 的控制接口")).firstMatch.exists,
            "服务器写好的说明要原样带出来")
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertFalse(item("clash.statusCard", in: app).exists, "连不上时不摆出状态与模式")
        XCTAssertFalse(app.segmentedControls["clash.mode"].exists)
        attachScreenshot("clash-offline-light-standard")
    }

    @MainActor
    func testOfflineDark() {
        let app = launch(.dark, .standard, scenario: "offline")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        attachScreenshot("clash-offline-dark-standard")
    }

    @MainActor
    func testLoadFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法读取 Clash 的状态"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["服务器内部错误，会继续自动重试"].exists, "服务器的原话加上会继续重试")
        let retry = app.buttons["重试"]
        XCTAssertTrue(retry.exists)
        attachScreenshot("clash-error-light-standard")
        retry.tap()
        XCTAssertTrue(app.staticTexts["无法读取 Clash 的状态"].waitForExistence(timeout: 10), "夹具里仍然失败，应当还是失败态")
    }

    // MARK: 切换模式

    @MainActor
    func testSwitchingTheModeShowsAToast() {
        let app = launch(.light, .standard)
        let global = app.segmentedControls["clash.mode"].buttons["全局"]
        XCTAssertTrue(global.waitForExistence(timeout: 12))
        tapWhenSettled(global)
        XCTAssertTrue(waitForToast("success", containing: "已切换到全局模式", in: app), "请求成功要有提示")
        attachScreenshot("clash-mode-toast-light-standard")
    }

    // MARK: 代理组详情

    @MainActor
    func testOpeningAGroupShowsItsNodes() {
        let app = launch(.light, .standard)
        let card = item("clash.group.自动故障转移", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(card)

        XCTAssertTrue(app.navigationBars["自动故障转移"].waitForExistence(timeout: 5), "详情页以组名为标题")
        XCTAssertTrue(summary(containing: "当前：🇭🇰 香港 01", in: app).exists, "成员列表的小标题写类型与当前节点")
        XCTAssertTrue(item("clash.node.🇭🇰 香港 01", in: app).isSelected, "当前在用的节点要标出来")
        XCTAssertFalse(item("clash.node.🇯🇵 日本/东京 02", in: app).isSelected)
        XCTAssertTrue(item("clash.node.🇯🇵 日本/东京 02", in: app).label.contains("超时"), "测速失败要写成「超时」")
        XCTAssertTrue(item("clash.node.🇺🇸 美国 04", in: app).label.contains("845 ms"))
        XCTAssertTrue(app.buttons["clash.group.test"].isEnabled)
        XCTAssertFalse(app.buttons["clash.group.unpin"].exists, "没钉住就没有「取消固定」")
        attachScreenshot("clash-group-light-standard")

        // 退回根页面，状态与代理组都还在。
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("clash.group.自动故障转移", in: app).exists)
    }

    /// 测速与取消固定是这一页的操作，在导航栏右侧（只有图标，靠无障碍标签说话），页面内容里不再有第二份。
    @MainActor
    func testGroupActionsLiveInTheNavigationBar() {
        let app = launch(.light, .standard, scenario: "pinned")
        tapWhenSettled(item("clash.group.自动故障转移", in: app))
        let bar = app.navigationBars["自动故障转移"]
        XCTAssertTrue(bar.waitForExistence(timeout: 5))
        for (id, label) in [("clash.group.test", "测速"), ("clash.group.unpin", "取消固定")] {
            let button = bar.buttons[id]
            XCTAssertTrue(button.exists, "「\(label)」在导航栏里")
            XCTAssertTrue(button.isHittable, "「\(label)」点得到")
            XCTAssertEqual(button.label, label, "只有图标的按钮靠无障碍标签说话")
            XCTAssertEqual(app.descendants(matching: .any).matching(identifier: id).count, 1, "页面内容里不再有第二份「\(label)」")
        }
        XCTAssertLessThan(bar.buttons["clash.group.unpin"].frame.minX, bar.buttons["clash.group.test"].frame.minX)
        attachScreenshot("clash-group-navbar-light-standard")
    }

    /// 成员是一个分组里的几行：行间只有发丝线，行撑满分组容器。
    @MainActor
    func testNodesAreRowsOfOneCard() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("clash.group.自动故障转移", in: app))
        let first = item("clash.node.🇭🇰 香港 01", in: app)
        let second = item("clash.node.🇯🇵 日本/东京 02", in: app)
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertLessThan(second.frame.minY - first.frame.maxY, 2, "相邻两行贴在一起：\(first.frame) \(second.frame)")
        XCTAssertEqual(first.frame.width, second.frame.width, accuracy: 1)
        XCTAssertGreaterThanOrEqual(first.frame.width, app.frame.width - 40, "行撑满分组容器，只留页面左右的边距")
    }

    @MainActor
    func testOpeningAGroupDark() {
        let app = launch(.dark, .standard)
        tapWhenSettled(item("clash.group.自动故障转移", in: app))
        XCTAssertTrue(item("clash.group.nodes", in: app).waitForExistence(timeout: 5))
        attachScreenshot("clash-group-dark-standard")
    }

    @MainActor
    func testOpeningAGroupAccessibilityXL() {
        let app = launch(.light, .xl)
        let card = item("clash.group.自动故障转移", in: app)
        for _ in 0..<4 where !card.isHittable { app.swipeUp() }
        tapWhenSettled(card)
        XCTAssertTrue(item("clash.group.nodes", in: app).waitForExistence(timeout: 5))
        attachScreenshot("clash-group-light-xl")
    }

    @MainActor
    func testChoosingANodeShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("clash.group.自动故障转移", in: app))
        let node = item("clash.node.🇯🇵 日本/东京 02", in: app)
        XCTAssertTrue(node.waitForExistence(timeout: 5))
        tapWhenSettled(node)
        XCTAssertTrue(waitForToast("success", containing: "已选择「🇯🇵 日本/东京 02」", in: app))
        attachScreenshot("clash-choose-toast-light-standard")
    }

    @MainActor
    func testChoosingARefusedNodeShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "select-refused")
        tapWhenSettled(item("clash.group.自动故障转移", in: app))
        tapWhenSettled(item("clash.node.🇯🇵 日本/东京 02", in: app))
        XCTAssertTrue(waitForToast("error", containing: "这个代理组里没有这个节点。", in: app), "被拒绝时要把服务器的原话说出来")
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
        attachScreenshot("clash-choose-refused-light-standard")
    }

    @MainActor
    func testTestingAGroupShowsAToast() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("clash.group.自动故障转移", in: app))
        tapWhenSettled(app.buttons["clash.group.test"])
        XCTAssertTrue(waitForToast("success", containing: "测速完成：4 个节点里 3 个测通", in: app))
    }

    @MainActor
    func testPinnedGroupOffersUnpin() {
        let app = launch(.light, .standard, scenario: "pinned")
        let card = item("clash.group.自动故障转移", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertTrue(card.label.contains("（已固定）"), "根页面的卡片上也要看得出被钉住")
        tapWhenSettled(card)

        XCTAssertTrue(summary(containing: "（已固定）", in: app).exists, "详情页的小标题也要看得出被钉住")
        XCTAssertTrue(item("clash.node.🇯🇵 日本/东京 02", in: app).label.contains("已固定"), "被钉住的节点要写「已固定」")
        let unpin = app.buttons["clash.group.unpin"]
        XCTAssertTrue(unpin.exists)
        attachScreenshot("clash-pinned-light-standard")

        tapWhenSettled(unpin)
        XCTAssertTrue(waitForToast("success", containing: "已取消固定，「自动故障转移」恢复自动选择", in: app))
    }

    @MainActor
    func testUnselectableGroupExplainsItself() {
        let app = launch(.light, .standard)
        tapWhenSettled(item("clash.group.负载均衡", in: app))
        XCTAssertTrue(
            app.staticTexts["这个组由内核自动分配，不能手动选择节点。"].waitForExistence(timeout: 5), "要说明为什么不能选")
        XCTAssertTrue(item("clash.group.nodes", in: app).exists, "成员照样列出来、看得到延迟")
        attachScreenshot("clash-group-unselectable-light-standard")
    }

    // MARK: 订阅

    @MainActor
    func testRefreshingTheSubscriptionShowsAToast() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        let refresh = app.buttons["clash.subscription.refresh"]
        for _ in 0..<4 where !refresh.isHittable { app.swipeUp() }
        tapWhenSettled(refresh)
        XCTAssertTrue(waitForToast("success", containing: "订阅已更新，现在有 15 个节点", in: app))
        attachScreenshot("clash-subscription-toast-light-standard")
    }

    @MainActor
    func testSubscriptionFailureShowsItsReasonAndTheServersWords() {
        let app = launch(.light, .standard, scenario: "refresh-failed")
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        let refresh = app.buttons["clash.subscription.refresh"]
        for _ in 0..<4 where !refresh.isHittable { app.swipeUp() }
        XCTAssertTrue(item("clash.subscription.error", in: app).exists, "上一次失败的原因要摆在卡片里")
        XCTAssertTrue(item("clash.subscription.warning", in: app).exists, "设置警告要摆出来")
        attachScreenshot("clash-subscription-failed-light-standard")

        tapWhenSettled(refresh)
        XCTAssertTrue(
            waitForToast("error", containing: "订阅服务器说没有权限（HTTP 403）：多半是链接过期了。", in: app), "拉不到时要把服务器的原话说出来")
        XCTAssertFalse(item("toast.success", in: app).exists)
    }

    @MainActor
    func testSubscriptionDark() {
        let app = launch(.dark, .standard, scenario: "refresh-failed")
        XCTAssertTrue(item("clash.statusCard", in: app).waitForExistence(timeout: 12))
        let refresh = app.buttons["clash.subscription.refresh"]
        for _ in 0..<4 where !refresh.isHittable { app.swipeUp() }
        attachScreenshot("clash-subscription-failed-dark-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("clash", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// summary 是组详情页成员列表上方的小标题（类型与当前节点）：它是分组的标题，没有标识符，按文字找。
    @MainActor
    private func summary(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
}
