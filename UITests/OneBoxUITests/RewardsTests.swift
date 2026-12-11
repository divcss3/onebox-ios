import XCTest

/// 微软积分界面测试：夹具回放，不连真实服务器。
/// 夹具是静态回放：点了运行、停止、应用变更之后重读到的还是原来那份总览，所以「点完之后页面变成什么样」只在单元测试里验；
/// 这里验的是各种状态的样子、点了之后有没有请求出去（提示是请求成功或被拒绝才有的）、折叠的内容点得开。
final class RewardsTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 各种状态的样子

    @MainActor
    func testDefaultLight() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("rewards.headline", in: app).label, "空闲")
        XCTAssertTrue(item("rewards.detail", in: app).label.contains("Rewards 3.1.2"))
        XCTAssertTrue(item("rewards.detail", in: app).label.contains("已运行 1 天 2 小时"))
        XCTAssertEqual(item("rewards.release.ok", in: app).label, "已是最新")
        XCTAssertTrue(item("rewards.schedule.edit", in: app).label.contains("每天 8–12 点之间随机（北京时间）"))
        XCTAssertTrue(item("rewards.schedule.edit", in: app).label.contains("今天最早 10:23 开始"))
        XCTAssertTrue(app.buttons["rewards.run"].isEnabled)
        XCTAssertFalse(app.buttons["rewards.stop"].exists, "空闲时没有「停止」")
        XCTAssertFalse(app.buttons["rewards.apply"].exists, "没有待应用的变更就没有「应用变更」")
        XCTAssertFalse(item("rewards.pending", in: app).exists)
        attachScreenshot("rewards-default-light-standard")

        XCTAssertEqual(item("rewards.account.1.email", in: app).label, "alice@example.test")
        XCTAssertTrue(
            item("rewards.account.1.meta", in: app).label.contains("账号 1 · 地区 auto · 语言 en · 两步验证 · 代理 127.0.0.1:8080"))
        XCTAssertTrue(item("rewards.account.1.balance", in: app).label.contains("12,345"))
        XCTAssertTrue(item("rewards.account.1.lastRun", in: app).label.contains("获得 +35 分"))
        XCTAssertTrue(item("rewards.account.1.lastRun", in: app).label.contains("部分完成"), "状态用词说出来，不只靠颜色")
        XCTAssertEqual(item("rewards.account.1.nextRun", in: app).label, "计划今天 10:23 运行")
        XCTAssertTrue(item("rewards.account.2.missingPassword", in: app).exists)
        XCTAssertTrue(item("rewards.account.2.noRuns", in: app).exists)
        XCTAssertFalse(item("rewards.account.2.details.toggle", in: app).exists, "没有运行明细就没有折叠")
        app.swipeUp()
        attachScreenshot("rewards-default-light-scrolled")
    }

    @MainActor
    func testDefaultDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        attachScreenshot("rewards-default-dark-standard")
        app.swipeUp()
        attachScreenshot("rewards-default-dark-scrolled")
    }

    @MainActor
    func testDefaultAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["rewards.run"].exists, "大字号下按钮仍然在")
        attachScreenshot("rewards-default-light-xl")
        app.swipeUp()
        attachScreenshot("rewards-default-light-xl-scrolled")
        app.swipeUp()
        attachScreenshot("rewards-default-light-xl-scrolled-more")
    }

    // MARK: 任务明细

    @MainActor
    func testTaskDetailsAreFoldedUntilOpened() {
        let app = launch(.light, .standard)
        let toggle = item("rewards.account.1.details.toggle", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 12))
        XCTAssertEqual(toggle.value as? String, "已折叠")
        XCTAssertGreaterThanOrEqual(toggle.frame.width, app.frame.width - 40, "折叠行撑满账号的卡片：\(toggle.frame)")
        XCTAssertFalse(item("rewards.account.1.tasks", in: app).exists, "折着的内容不在界面里")
        XCTAssertTrue(
            item("rewards.account.1.details.summary", in: app).label.contains("未完成 2 项 · 已完成 3 项 · 其他 2 项"),
            "折着时标题旁带着概要")

        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        tapWhenSettled(toggle)
        XCTAssertEqual(toggle.value as? String, "已展开")
        XCTAssertTrue(item("rewards.account.1.tasks", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("rewards.account.1.partialNote", in: app).exists, "部分完成要说明不是出错")
        XCTAssertTrue(app.staticTexts["上次运行的任务"].exists, "夹具里的上次运行在很久以前，不能叫「今日任务」")
        XCTAssertTrue(app.staticTexts["打卡卡片"].exists)
        XCTAssertFalse(item("rewards.account.1.details.summary", in: app).exists, "展开后概要在内容里，标题旁不再重复")
        attachScreenshot("rewards-tasks-light-standard")
        app.swipeUp()
        attachScreenshot("rewards-tasks-light-scrolled")

        // 截图时往上滚了一屏，标题行已经在屏幕外、导航栏下面：先滚回来再点，不指望自动滚动落在点得到的位置上。
        for _ in 0..<6 where !toggle.isHittable { app.swipeDown() }
        tapWhenSettled(toggle)
        XCTAssertTrue(waitForDisappearance(of: item("rewards.account.1.tasks", in: app), timeout: 5), "再点一次收起来")
    }

    @MainActor
    func testTaskDetailsDark() {
        let app = launch(.dark, .standard)
        let toggle = item("rewards.account.1.details.toggle", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 12))
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        tapWhenSettled(toggle)
        XCTAssertTrue(item("rewards.account.1.tasks", in: app).waitForExistence(timeout: 5))
        attachScreenshot("rewards-tasks-dark-standard")
    }

    @MainActor
    func testTaskDetailsAccessibilityXL() {
        let app = launch(.light, .xl)
        let toggle = item("rewards.account.1.details.toggle", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 12))
        for _ in 0..<8 where !toggle.isHittable { app.swipeUp() }
        tapWhenSettled(toggle)
        XCTAssertTrue(item("rewards.account.1.tasks", in: app).waitForExistence(timeout: 5))
        attachScreenshot("rewards-tasks-light-xl")
    }

    @MainActor
    func testOtherTasksAreFoldedToo() {
        let app = launch(.light, .standard)
        let toggle = item("rewards.account.1.details.toggle", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 12))
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        tapWhenSettled(toggle)
        let other = item("rewards.account.1.other.toggle", in: app)
        XCTAssertTrue(other.waitForExistence(timeout: 5))
        XCTAssertTrue(other.label.contains("另外 2 项：账号没有或脚本不处理"))
        XCTAssertEqual(other.value as? String, "已折叠")
        XCTAssertFalse(item("rewards.account.1.task.unavailable", in: app).exists)
        for _ in 0..<4 where !other.isHittable { app.swipeUp() }
        tapWhenSettled(other)
        XCTAssertTrue(item("rewards.account.1.task.unavailable", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("rewards.account.1.task.not_applicable", in: app).exists)
        attachScreenshot("rewards-other-tasks-light-standard")
    }

    // MARK: 其他状态

    @MainActor
    func testRunningShowsProgressAndOffersStop() {
        let app = launch(.light, .standard, scenario: "running")
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("rewards.headline", in: app).label, "正在运行任务")
        XCTAssertEqual(
            item("rewards.progress", in: app).label, "正在处理 alice@example.test · 已处理 1/2 个账号 · 本轮已获得 +15 分")
        XCTAssertTrue(app.buttons["rewards.stop"].isEnabled)
        XCTAssertFalse(app.buttons["rewards.run"].isEnabled, "有任务在跑时不能再运行")
        attachScreenshot("rewards-running-light-standard")
    }

    @MainActor
    func testRunningDark() {
        let app = launch(.dark, .standard, scenario: "running")
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        attachScreenshot("rewards-running-dark-standard")
    }

    @MainActor
    func testPendingApplyOffersApplyInsteadOfRun() {
        let app = launch(.light, .standard, scenario: "pending-apply")
        XCTAssertTrue(item("rewards.pending", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("rewards.pending", in: app).label.contains("账号有变更还没生效"))
        XCTAssertFalse(item("rewards.pending", in: app).label.contains("任务运行结束后才能应用"))
        XCTAssertTrue(app.buttons["rewards.apply"].isEnabled)
        XCTAssertFalse(app.buttons["rewards.run"].isEnabled, "有待应用的变更时不能运行")
        attachScreenshot("rewards-pending-light-standard")
    }

    @MainActor
    func testUpdateAvailableShowsALink() {
        let app = launch(.light, .standard, scenario: "update-available")
        XCTAssertTrue(item("rewards.release.link", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("rewards.release.link", in: app).label.contains("有新版本 v3.2.0"))
        XCTAssertTrue(item("rewards.release.checked", in: app).label.hasPrefix("检测于"))
        attachScreenshot("rewards-update-light-standard")
    }

    @MainActor
    func testLegacyCronIsExplained() {
        let app = launch(.light, .standard, scenario: "legacy-cron")
        XCTAssertTrue(item("rewards.legacy", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("rewards.legacy", in: app).label.contains("选「开启」并保存"))
        XCTAssertTrue(item("rewards.schedule.edit", in: app).label.contains("每天 09:00（容器自带，固定时刻）"))
        XCTAssertTrue(item("rewards.release.pending", in: app).exists, "还没检测过版本")
        attachScreenshot("rewards-legacy-light-standard")
    }

    @MainActor
    func testFailedAccountShowsItsErrorInRed() {
        let app = launch(.light, .standard, scenario: "account-failed")
        XCTAssertTrue(item("rewards.account.1.error", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(item("rewards.account.1.error", in: app).label.contains("上次的错误：Login failed: fixture"))
        XCTAssertTrue(item("rewards.degraded", in: app).exists, "有几块数据没读到要说一句")
        XCTAssertTrue(item("rewards.release.error", in: app).label.hasPrefix("request timed out"))
        XCTAssertFalse(item("rewards.account.1.details.toggle", in: app).exists, "没有任务明细的失败，错误就在外面")
        attachScreenshot("rewards-failed-light-standard")
    }

    @MainActor
    func testNoAccountsInvitesTheFirstOne() {
        let app = launch(.light, .standard, scenario: "no-accounts")
        XCTAssertTrue(item("rewards.noAccounts", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("rewards.noAccounts", in: app).label, "还没有账号，点「添加账号」加入第一个。")
        XCTAssertTrue(item("rewards.schedule.edit", in: app).label.contains("已关闭"))
        XCTAssertTrue(app.buttons["rewards.noAccounts.add"].exists, "空着的账号组里直接有一行「添加账号」，话里说的「点添加账号」找得到")
        attachScreenshot("rewards-empty-light-standard")
    }

    /// 空状态里的「添加账号」与导航栏上的是同一件事：点了打开添加的表单。
    @MainActor
    func testEmptyStateAddOpensTheForm() {
        let app = launch(.light, .standard, scenario: "no-accounts")
        let add = app.buttons["rewards.noAccounts.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 12))
        tapWhenSettled(add)
        XCTAssertTrue(app.textFields["rewards.form.email"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testNotInstalledTellsTheAdminWhatToDo() {
        let app = launch(.light, .standard, scenario: "not-installed")
        XCTAssertTrue(item("rewards.notInstalled", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Rewards 服务还没有安装"].exists)
        XCTAssertFalse(item("rewards.serviceCard", in: app).exists, "没装时没有服务卡")
        XCTAssertFalse(app.buttons["rewards.addAccount"].exists, "没装时没有账号可加，导航栏上也没有添加")
        attachScreenshot("rewards-not-installed-light-standard")
    }

    @MainActor
    func testServiceDownExplainsItself() {
        let app = launch(.light, .standard, scenario: "service-down")
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        XCTAssertEqual(item("rewards.headline", in: app).label, "服务未连接")
        XCTAssertEqual(item("rewards.detail", in: app).label, "连不上 Rewards 服务，请确认容器正在运行")
        XCTAssertFalse(app.buttons["rewards.run"].isEnabled)
        attachScreenshot("rewards-service-down-light-standard")
    }

    @MainActor
    func testLoadFailureOffersRetry() {
        let app = launch(.light, .standard, scenario: "error")
        XCTAssertTrue(app.staticTexts["无法加载 Rewards 的状态"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Rewards 服务的响应无法识别"].exists, "服务器的原话要摆出来")
        let retry = app.buttons["重试"]
        XCTAssertTrue(retry.exists)
        attachScreenshot("rewards-error-light-standard")
        retry.tap()
        XCTAssertTrue(app.staticTexts["无法加载 Rewards 的状态"].waitForExistence(timeout: 10), "夹具里仍然失败，应当还是失败态")
    }

    // MARK: 三个操作

    @MainActor
    func testRunShowsAToast() {
        let app = launch(.light, .standard)
        let run = app.buttons["rewards.run"]
        XCTAssertTrue(run.waitForExistence(timeout: 12))
        tapWhenSettled(run)
        XCTAssertTrue(waitForToast("success", containing: "已开始运行", in: app))
        attachScreenshot("rewards-run-toast-light-standard")
    }

    @MainActor
    func testRunRefusedShowsTheServersWords() {
        let app = launch(.light, .standard, scenario: "run-refused")
        tapWhenSettled(app.buttons["rewards.run"])
        XCTAssertTrue(waitForToast("error", containing: "账号有还没应用的变更，请先点「应用变更」", in: app))
        XCTAssertFalse(item("toast.success", in: app).exists, "被拒绝了不能同时说成功")
        XCTAssertTrue(app.buttons["rewards.run"].isEnabled, "失败后按钮回来")
    }

    @MainActor
    func testStopShowsAToast() {
        let app = launch(.light, .standard, scenario: "running")
        tapWhenSettled(app.buttons["rewards.stop"])
        XCTAssertTrue(waitForToast("success", containing: "已发出停止指令", in: app))
    }

    @MainActor
    func testApplyShowsRestarting() {
        let app = launch(.light, .standard, scenario: "pending-apply")
        tapWhenSettled(app.buttons["rewards.apply"])
        XCTAssertTrue(waitForToast("success", containing: "正在重启服务，几秒后账号变更生效", in: app))
        // 夹具里的总览一直说有待应用的变更，所以页面停在「正在重启」，直到耐心用完。
        waitUntil(item("rewards.headline", in: app), "label == '正在重启'", "点了应用变更之后标题要写「正在重启」")
        XCTAssertFalse(item("rewards.pending", in: app).exists, "正在重启时不再提示「有变更还没生效」")
        XCTAssertFalse(app.buttons["rewards.run"].isEnabled)
        attachScreenshot("rewards-restarting-light-standard")
    }

    // MARK: 版式

    /// 第一次读之前是几块骨架卡片，不是一行「正在加载…」；还不知道装没装，导航栏上也没有添加账号。
    @MainActor
    func testLoadingShowsSkeletonsInsteadOfALine() {
        let app = launch(.light, .standard, scenario: "loading")
        let bars = app.descendants(matching: .any).matching(identifier: "loadState.loading")
        XCTAssertTrue(bars.firstMatch.waitForExistence(timeout: 12))
        XCTAssertGreaterThan(bars.firstMatch.frame.height, 30, "加载中是几行骨架，不是一行字：\(bars.firstMatch.frame)")
        XCTAssertGreaterThanOrEqual(
            bars.firstMatch.frame.width, app.frame.width - 80, "骨架撑满卡片的宽：\(bars.firstMatch.frame)")
        XCTAssertEqual(bars.count, 1, "几块占位只有第一块对读屏可见，「正在加载…」不连读几遍")
        XCTAssertFalse(item("rewards.serviceCard", in: app).exists, "还没读到就没有服务")
        XCTAssertFalse(app.buttons["rewards.addAccount"].exists, "还不知道装没装，没有添加账号")
        attachScreenshot("rewards-loading-light-standard")
    }

    @MainActor
    func testLoadingDark() {
        let app = launch(.dark, .standard, scenario: "loading")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(identifier: "loadState.loading").firstMatch.waitForExistence(
                timeout: 12))
        attachScreenshot("rewards-loading-dark-standard")
    }

    /// 服务是一个分组：状态在上，下面是整行的操作；运行在前、危险的停止在最后，行与行之间只隔一条发丝线。
    @MainActor
    func testServiceActionsAreFullWidthRowsOfTheServiceGroup() {
        let app = launch(.light, .standard, scenario: "running")
        let card = item("rewards.serviceCard", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        let run = app.buttons["rewards.run"]
        let stop = app.buttons["rewards.stop"]
        XCTAssertTrue(stop.exists)
        for button in [run, stop] {
            XCTAssertGreaterThanOrEqual(button.frame.width, app.frame.width - 40, "整行都是按钮：\(button.frame)")
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, "热区不小于 44 pt：\(button.frame)")
            XCTAssertGreaterThanOrEqual(button.frame.minX, card.frame.minX - 1, "按钮在分组里：\(button.frame) \(card.frame)")
            XCTAssertLessThanOrEqual(button.frame.maxX, card.frame.maxX + 1)
        }
        XCTAssertEqual(run.frame.minX, stop.frame.minX, accuracy: 1)
        XCTAssertGreaterThanOrEqual(stop.frame.minY, run.frame.maxY - 1, "停止在运行下面")
        XCTAssertLessThan(stop.frame.minY - run.frame.maxY, 2, "两行贴在一起，只隔一条发丝线")
    }

    /// 有待应用的变更时，「应用变更」是第一行，「立即运行」排在它后面。
    @MainActor
    func testApplyIsTheFirstRowWhenChangesArePending() {
        let app = launch(.light, .standard, scenario: "pending-apply")
        let apply = app.buttons["rewards.apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 12))
        let run = app.buttons["rewards.run"]
        XCTAssertGreaterThanOrEqual(apply.frame.width, app.frame.width - 40, "整行都是按钮：\(apply.frame)")
        XCTAssertGreaterThanOrEqual(run.frame.minY, apply.frame.maxY - 1, "运行在应用变更下面：\(apply.frame) \(run.frame)")
        XCTAssertLessThan(run.frame.minY - apply.frame.maxY, 2, "两行贴在一起，只隔一条发丝线")
    }

    /// 「添加账号」是这一页的操作，在导航栏右侧（只有图标，靠无障碍标签说话），页面内容里不再有第二份。
    @MainActor
    func testAddAccountLivesInTheNavigationBar() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("rewards.serviceCard", in: app).waitForExistence(timeout: 12))
        let bar = app.navigationBars["微软积分"]
        XCTAssertTrue(bar.exists)
        let add = bar.buttons["rewards.addAccount"]
        XCTAssertTrue(add.exists, "「添加账号」在导航栏里")
        XCTAssertTrue(add.isHittable, "「添加账号」点得到")
        XCTAssertEqual(add.label, "添加账号", "只有图标的按钮靠无障碍标签说话")
        XCTAssertEqual(
            app.descendants(matching: .any).matching(identifier: "rewards.addAccount").count, 1, "页面内容里不再有第二份")
        attachScreenshot("rewards-navbar-light-standard")
    }

    /// 定时运行是一整行：文字与修改的入口是同一个按钮，整行点得到、带箭头，旁白里读出计划再提示「修改定时运行」。
    @MainActor
    func testScheduleIsOneTappableRow() {
        let app = launch(.light, .standard)
        let row = app.buttons["rewards.schedule.edit"]
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        XCTAssertTrue(row.label.contains("定时运行"), "行里写着名字：\(row.label)")
        XCTAssertTrue(row.label.contains("每天 8–12 点之间随机（北京时间）"), "行里写着现在的计划：\(row.label)")
        XCTAssertGreaterThanOrEqual(row.frame.width, app.frame.width - 40, "整行都是按钮：\(row.frame)")
        XCTAssertGreaterThanOrEqual(row.frame.height, 44)
        XCTAssertFalse(item("rewards.schedule", in: app).exists, "文字不再是单独的一个元素")
    }

    /// 账号的三个操作是卡片底部的一行三格：各占三分之一宽、点得到、贴着卡片的左右边缘，不是靠右的三个小按钮。
    @MainActor
    func testAccountActionsAreAThreeCellStrip() {
        let app = launch(.light, .standard)
        let run = item("rewards.account.1.run", in: app)
        let edit = item("rewards.account.1.edit", in: app)
        let delete = item("rewards.account.1.delete", in: app)
        XCTAssertTrue(run.waitForExistence(timeout: 12))
        for _ in 0..<6 where !(run.isHittable && edit.isHittable && delete.isHittable) { app.swipeUp() }
        let card = item("rewards.account.1", in: app)
        let third = (app.frame.width - 40) / 3
        for cell in [run, edit, delete] {
            XCTAssertGreaterThanOrEqual(cell.frame.width, third, "每格占三分之一宽：\(cell.frame)")
            XCTAssertGreaterThanOrEqual(cell.frame.height, 44, "热区不小于 44 pt：\(cell.frame)")
            XCTAssertTrue(cell.isHittable)
        }
        XCTAssertEqual(run.frame.minY, edit.frame.minY, accuracy: 1, "三格在同一行")
        XCTAssertEqual(edit.frame.minY, delete.frame.minY, accuracy: 1)
        XCTAssertLessThan(run.frame.maxX, edit.frame.minX + 1, "运行、编辑、删除从左到右")
        XCTAssertLessThan(edit.frame.maxX, delete.frame.minX + 1)
        XCTAssertEqual(run.frame.minX, card.frame.minX, accuracy: 1, "贴着卡片左边：\(run.frame) \(card.frame)")
        XCTAssertEqual(delete.frame.maxX, card.frame.maxX, accuracy: 1, "贴着卡片右边：\(delete.frame) \(card.frame)")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("rewards", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }
}
