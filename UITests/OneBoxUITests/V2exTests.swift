import XCTest

/// V2EX 界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：签到成功后重读到的还是签到时服务器回的那份，列表与标签保存后的回应也是固定的一份，
/// 所以「保存后标签栏怎么变」「重读之后是什么」在单元测试里验；这里验各种状态的样子、点得到、树形回复的缩进与返回。
final class V2exTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 默认页与主题

    @MainActor
    func testDefaultLight() {
        let app = launch(.light)
        XCTAssertTrue(item("v2ex.tab.hot", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("v2ex.tab.qna", in: app).exists)
        XCTAssertTrue(app.buttons["v2ex.manageTabs"].exists)
        XCTAssertTrue(app.buttons["v2ex.refresh"].exists)

        XCTAssertFalse(item("v2ex.checkin", in: app).exists, "签到状态只在管理标签弹层里显示")

        let first = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        for piece in ["用 iOS 原生客户端看 V2EX 是什么体验", "程序员", "alice", "12 赞同", "7 条回复"] {
            XCTAssertTrue(first.label.contains(piece), "主题卡片应当包含「\(piece)」：\(first.label)")
        }
        XCTAssertFalse(first.label.contains("最后回复") || first.label.contains("frank"), "主题卡片不显示最后回复：\(first.label)")
        let second = item("v2ex.topic.1002", in: app)
        XCTAssertTrue(second.exists)
        XCTAssertFalse(second.label.contains("赞成") || second.label.contains("赞同"), "没有赞同数时不显示：\(second.label)")
        attachScreenshot("v2ex-default-light-standard")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark)
        XCTAssertTrue(item("v2ex.topic.1001", in: app).waitForExistence(timeout: 12))
        attachScreenshot("v2ex-default-dark-standard")
    }

    @MainActor
    func testSelectingQnaTabLoadsItsFeed() {
        let app = launch(.light)
        let hot = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(hot.waitForExistence(timeout: 12))
        tapWhenSettled(item("v2ex.tab.qna", in: app))
        let qna = item("v2ex.topic.2001", in: app)
        XCTAssertTrue(qna.waitForExistence(timeout: 10))
        XCTAssertTrue(qna.label.contains("问与答：有没有推荐的 iOS 原生开源客户端？"))
        XCTAssertTrue(qna.label.contains("3 赞同"))
        XCTAssertFalse(hot.exists, "换了标签之后上一标签的列表不再显示")
        attachScreenshot("v2ex-qna-light-standard")
    }

    @MainActor
    func testNodeTabLoadsMore() {
        let app = launch(.light, scenario: "node-tab")
        let shareTab = item("v2ex.tab.node:share", in: app)
        XCTAssertTrue(shareTab.waitForExistence(timeout: 12))
        tapWhenSettled(shareTab)
        XCTAssertTrue(item("v2ex.topic.2001", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("v2ex.topic.2002", in: app).exists)
        XCTAssertFalse(item("v2ex.topic.2003", in: app).exists)

        let more = item("v2ex.loadMore", in: app)
        XCTAssertTrue(more.exists)
        tapWhenSettled(more)
        XCTAssertTrue(item("v2ex.topic.2003", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(
            app.descendants(matching: .any).matching(identifier: "v2ex.topic.2002").count, 1, "重复的主题不会被追加两遍")
        XCTAssertTrue(waitForDisappearance(of: more, timeout: 5), "没有下一页后不再显示加载更多")
        attachScreenshot("v2ex-node-share-light-standard")
    }

    // MARK: 管理标签

    @MainActor
    func testManageTabsAddsNodeAndSaves() {
        let app = launch(.light)
        XCTAssertTrue(item("v2ex.topic.1001", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(app.buttons["v2ex.manageTabs"])
        XCTAssertTrue(item("v2ex.tabsSheet", in: app).waitForExistence(timeout: 10))
        let summary = item("v2ex.checkin.summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertEqual(summary.label, "今日未签到")
        XCTAssertTrue(app.buttons["v2ex.checkin.button"].exists, "未签到时显示签到按钮")
        XCTAssertTrue(item("v2ex.draftTab.hot", in: app).exists)
        XCTAssertTrue(item("v2ex.draftTab.qna", in: app).exists)
        XCTAssertFalse(app.buttons["v2ex.tab.up.hot"].isEnabled, "第一个不能上移")
        XCTAssertFalse(app.buttons["v2ex.tab.down.qna"].isEnabled, "最后一个不能下移")

        let addShare = item("v2ex.addNode.share", in: app)
        XCTAssertTrue(addShare.waitForExistence(timeout: 10), "打开弹层先搜一次热门节点")
        tapWhenSettled(addShare)
        XCTAssertTrue(item("v2ex.draftTab.node:share", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(item("v2ex.addNode.share", in: app).isEnabled, "已经加过的节点不能再加")

        tapWhenSettled(item("v2ex.tab.up.node:share", in: app))
        XCTAssertGreaterThan(
            item("v2ex.draftTab.qna", in: app).frame.minY, item("v2ex.draftTab.node:share", in: app).frame.minY,
            "上移之后节点标签排在问与答前面")
        attachScreenshot("v2ex-tabs-sheet-light-standard")

        tapWhenSettled(app.buttons["v2ex.saveTabs"])
        XCTAssertTrue(waitForDisappearance(of: item("v2ex.tabsSheet", in: app), timeout: 10))
        XCTAssertTrue(waitForToast("success", containing: "已保存标签", in: app))
        XCTAssertTrue(item("v2ex.tab.node:share", in: app).waitForExistence(timeout: 10), "保存后的标签栏有刚加的节点")
    }

    @MainActor
    func testTabsSheetRemoveKeepsAtLeastOne() {
        let app = launch(.light)
        XCTAssertTrue(item("v2ex.topic.1001", in: app).waitForExistence(timeout: 12))
        tapWhenSettled(app.buttons["v2ex.manageTabs"])
        XCTAssertTrue(item("v2ex.draftTab.qna", in: app).waitForExistence(timeout: 10))
        tapWhenSettled(item("v2ex.tab.remove.qna", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("v2ex.draftTab.qna", in: app), timeout: 5))
        XCTAssertFalse(item("v2ex.tab.remove.hot", in: app).isEnabled, "只剩一个标签时不能再移除")
        tapWhenSettled(app.buttons["v2ex.cancelTabs"])
        XCTAssertTrue(waitForDisappearance(of: item("v2ex.tabsSheet", in: app), timeout: 10))
        XCTAssertTrue(item("v2ex.tab.qna", in: app).exists, "取消后原标签不变")
    }

    // MARK: 主题详情

    @MainActor
    func testTopicDetailShowsMarkdownTreeRepliesAndThanks() {
        let app = launch(.light)
        let card = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(card)
        XCTAssertTrue(item("v2ex.topic.page", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("v2ex.topic.title", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(item("v2ex.topic.title", in: app).label, "用 iOS 原生客户端看 V2EX 是什么体验")
        XCTAssertFalse(item("v2ex.checkin", in: app).exists, "主题详情也不显示签到状态")
        XCTAssertTrue(app.staticTexts["正文标题"].waitForExistence(timeout: 10), "Markdown 标题渲染出来")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "加粗")).firstMatch.exists,
            "Markdown 行内格式渲染成文字")
        XCTAssertTrue(app.buttons["v2ex.topic.refresh"].exists)
        attachScreenshot("v2ex-topic-light-standard")

        // 滚到回复区：第一条与它的子回复有缩进差，感谢数挂着红色爱心的无障碍说明。
        let root = item("v2ex.reply.201", in: app)
        XCTAssertTrue(reveal(root, in: app), "应当滚到第一条回复")
        let nested = item("v2ex.reply.202", in: app)
        XCTAssertTrue(nested.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(nested.frame.minX, root.frame.minX, "子回复比根回复更靠右")
        let thanks = item("v2ex.reply.thanks.202", in: app)
        XCTAssertTrue(thanks.exists)
        XCTAssertEqual(thanks.label, "4 次感谢")
        XCTAssertTrue(item("v2ex.reply.op.201", in: app).exists, "楼主的回复带楼主徽标")
        dragPage(in: app, up: true, x: 0.5)
        attachScreenshot("v2ex-topic-replies-light-standard")

        // 继续往下：第五层嵌套的回复缩进与第四层相同（超过 4 层不再继续加深）。
        let deep4 = item("v2ex.reply.205", in: app)
        let deep5 = item("v2ex.reply.206", in: app)
        var swipes = 0
        while swipes < 12, !(deep4.exists && deep5.exists && deep5.frame.midY < app.frame.maxY - 140) {
            dragPage(in: app, up: true, x: 0.5)
            swipes += 1
        }
        XCTAssertTrue(deep4.exists && deep5.exists, "应当滚到更深的嵌套回复")
        XCTAssertEqual(deep4.frame.minX, deep5.frame.minX, accuracy: 1, "超过 4 层不再继续缩进")
        attachScreenshot("v2ex-topic-deep-light-standard")

        // 退回去回到列表
        app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(item("v2ex.topic.1001", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testTopicDark() {
        let app = launch(.dark)
        let card = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(card)
        XCTAssertTrue(item("v2ex.topic.page", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("v2ex.topic.title", in: app).waitForExistence(timeout: 10))
        attachScreenshot("v2ex-topic-dark-standard")
        let external = app.images["站外图片"]
        for _ in 0..<8 where !(external.exists && external.isHittable) {
            dragPage(in: app, up: true, x: 0.5)
        }
        XCTAssertTrue(external.waitForExistence(timeout: 10), "详情页可见的外链图片自动直连显示")
        XCTAssertTrue(external.isHittable)
        attachScreenshot("v2ex-topic-external-dark-standard")
        let fallback = app.links["无法显示的图片"]
        for _ in 0..<4 where !(fallback.exists && fallback.isHittable) {
            dragPage(in: app, up: true, x: 0.5)
        }
        XCTAssertTrue(fallback.waitForExistence(timeout: 10), "加载失败的外链图片回退为链接")
        XCTAssertTrue(fallback.isHittable)
        attachScreenshot("v2ex-topic-external-fallback-dark-standard")
    }

    @MainActor
    func testTopicExternalImagesLoadAndFallback() {
        let app = launch(.light)
        let card = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        XCTAssertFalse(app.images["站外图片"].exists, "列表预览不加载外链图片")
        tapWhenSettled(card)
        XCTAssertTrue(item("v2ex.topic.page", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["正文标题"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.images["站外图片"].exists, "屏外的外链图片不预加载")

        let loaded = app.images["站外图片"]
        for _ in 0..<10 where !(loaded.exists && loaded.isHittable) {
            dragPage(in: app, up: true, x: 0.5)
        }
        XCTAssertTrue(loaded.waitForExistence(timeout: 10), "滚动到可见区域后自动加载外链图片")
        XCTAssertTrue(loaded.isHittable)
        attachScreenshot("v2ex-topic-external-image-light-standard")

        let fallback = app.links["无法显示的图片"]
        for _ in 0..<6 where !(fallback.exists && fallback.isHittable) {
            dragPage(in: app, up: true, x: 0.5)
        }
        XCTAssertTrue(fallback.exists, "加载失败的外链图片回退为链接")
        XCTAssertTrue(fallback.isHittable)
        attachScreenshot("v2ex-topic-external-fallback-light-standard")
    }

    // MARK: 签到

    @MainActor
    func testManualCheckinFromDefault() {
        let app = launch(.light)
        let card = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(app.buttons["v2ex.manageTabs"])
        let button = app.buttons["v2ex.checkin.button"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        XCTAssertEqual(item("v2ex.checkin.summary", in: app).label, "今日未签到")
        tapWhenSettled(button)
        XCTAssertTrue(waitForToast("success", containing: "今日已签到", in: app))
        waitUntil(
            item("v2ex.checkin.summary", in: app), "label == '今日已签到，已连续登录 3 天'", "签到成功后状态换成已签到")
        XCTAssertTrue(waitForDisappearance(of: button, timeout: 5), "签过之后不再显示签到按钮")
    }

    @MainActor
    func testCheckinFailureExplainsAndRetries() {
        let app = launch(.light, scenario: "checkin-failed")
        let card = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(app.buttons["v2ex.manageTabs"])
        let error = item("v2ex.checkin.error", in: app)
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        XCTAssertEqual(item("v2ex.checkin.summary", in: app).label, "签到失败")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "A2 Cookie 已失效")).firstMatch.exists)
        XCTAssertTrue(app.buttons["v2ex.checkin.retry"].exists)
        attachScreenshot("v2ex-checkin-failed-light-standard")

        tapWhenSettled(item("v2ex.checkin.retry", in: app))
        XCTAssertTrue(waitForToast("success", containing: "今日已签到", in: app))
        XCTAssertTrue(waitForDisappearance(of: error, timeout: 10))
        XCTAssertEqual(item("v2ex.checkin.summary", in: app).label, "今日已签到，已连续登录 3 天")
    }

    // MARK: 加载、失败与空状态

    @MainActor
    func testLoadingShowsSkeleton() {
        let app = launch(.light, scenario: "feed-loading")
        let loading = app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 12))
        XCTAssertFalse(item("v2ex.topic.1001", in: app).exists, "还没读到列表时不摆出主题")
        attachScreenshot("v2ex-loading-light-standard")
    }

    @MainActor
    func testFeedFailureOffersRetry() {
        let app = launch(.light, scenario: "feed-error")
        XCTAssertTrue(item("inlineAlert", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["无法加载列表"].exists)
        XCTAssertTrue(app.staticTexts["读取 V2EX 列表失败，请稍后重试"].exists)
        XCTAssertTrue(app.buttons["inlineAlert.retry"].exists)
        attachScreenshot("v2ex-error-light-standard")
    }

    @MainActor
    func testEmptyFeedShowsEmptyState() {
        let app = launch(.light, scenario: "feed-empty")
        XCTAssertTrue(app.staticTexts["没有帖子"].waitForExistence(timeout: 12))
        XCTAssertTrue(item("emptyState", in: app).exists)
        attachScreenshot("v2ex-empty-light-standard")
    }

    @MainActor
    func testTopicFailureOffersRetry() {
        let app = launch(.light, scenario: "topic-error")
        let card = item("v2ex.topic.1001", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        tapWhenSettled(card)
        XCTAssertTrue(item("v2ex.topic.page", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["无法加载帖子"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["读取 V2EX 帖子失败，请稍后重试"].exists)
        XCTAssertTrue(app.buttons["inlineAlert.retry"].exists)
        attachScreenshot("v2ex-topic-error-light-standard")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("v2ex", appearance, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, swipes: Int = 16) -> Bool {
        var tries = 0
        while !(element.exists && element.isHittable), tries < swipes {
            dragPage(in: app, up: true, x: 0.5)
            tries += 1
        }
        return element.exists
    }
}
