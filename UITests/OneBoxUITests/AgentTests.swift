import XCTest

/// Agent 界面测试（状态、会话列表、改名与删除）：夹具回放（`Fixtures/agent/`），不连真实服务器，更不会向真实的 Codex 发消息。
/// 默认夹具：Codex 连着，两家服务商都能用（OpenRouter 的模型是 `fixture/model-a:free`，今天还剩 37 / 50 次）；
/// 会话列表第一页四个（第二个正在运行、第三个没有名字，下面还有更早的），第二页两个；DeepSeek 余额 ¥18.79。
/// `disconnected`、`not-installed` 是 Codex 服务有问题，`empty`、`error` 是会话列表为空与读失败，
/// `rename-error`、`delete-error` 是改名与删除被服务器拒绝，`threads-loading` 是读会话列表迟迟不回（看骨架）。
final class AgentTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: 导航栏

    @MainActor
    func testTitleAndSessionsLiveInTheNavigationBar() {
        let app = launch(.light, .standard)
        let title = item("agent.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        let bar = app.navigationBars.firstMatch
        XCTAssertTrue(bar.exists)
        XCTAssertLessThanOrEqual(title.frame.maxY, bar.frame.maxY + 1, "名字是导航栏的标题，不是页面内容里的一块头")
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 24, "标题居中")
        let sessions = bar.buttons["agent.threads.open"]
        XCTAssertTrue(sessions.exists, "「会话」是导航栏右侧的图标")
        XCTAssertEqual(sessions.label, "会话")
        XCTAssertFalse(item("agent.header", in: app).exists, "页面里不再自己画一条头")
        XCTAssertFalse(bar.buttons["agent.new"].exists, "已经在写新会话，没有「新会话」")
        attachScreenshot("agent-navbar-light-standard")
    }

    @MainActor
    func testStartingANewSessionIsOneTapAwayWhileReadingAThread() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-1", in: app))
        waitUntil(item("agent.title", in: app), "label == '排查磁盘占用'", "先进了一个会话")

        let bar = app.navigationBars.firstMatch
        let new = bar.buttons["agent.new"]
        XCTAssertTrue(new.waitForExistence(timeout: 5), "看已有会话时，导航栏里有「新会话」")
        XCTAssertEqual(new.label, "新会话")
        tapWhenSettled(new)
        waitUntil(item("agent.title", in: app), "label == '新会话'", "回到写新会话")
        XCTAssertTrue(item("agent.introCard", in: app).exists)
        XCTAssertFalse(bar.buttons["agent.new"].exists, "已经在写新会话，按钮收起")
    }

    @MainActor
    func testTheProviderTagSitsUnderTheTitle() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-2", in: app))
        let tag = item("agent.provider", in: app)
        XCTAssertTrue(tag.waitForExistence(timeout: 10), "OpenRouter 的会话标出服务商")
        let title = item("agent.title", in: app)
        XCTAssertGreaterThan(tag.frame.minY, title.frame.midY, "服务商的小字在名字下面")
        XCTAssertLessThanOrEqual(tag.frame.maxY, app.navigationBars.firstMatch.frame.maxY + 1, "也在导航栏里")
    }

    // MARK: 新会话

    @MainActor
    func testNewSessionShowsTheIntroAndTheOpenRouterUsage() {
        let app = launch(.light, .standard)
        let title = item("agent.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertEqual(title.label, "新会话")
        XCTAssertFalse(item("agent.provider", in: app).exists, "写新会话时头上不标服务商")
        XCTAssertEqual(
            item("agent.intro", in: app).label, "直接用中文说想做什么，Codex 会在这台服务器上查看、排查；打开输入框下面的「允许修改文件」后，也可以让它修改。")
        let sandbox = item("agent.intro.sandbox", in: app).label
        XCTAssertTrue(sandbox.contains("默认只读：不能写文件，命令里也不能联网"))
        XCTAssertTrue(sandbox.hasSuffix("工作目录：/srv/example-workdir。"), "管理员设了工作目录就写出来")
        XCTAssertTrue(app.segmentedControls["agent.provider.choice"].buttons["OpenRouter"].isSelected, "默认 OpenRouter")
        XCTAssertTrue(app.staticTexts["一个会话从头到尾用同一家，开始后不能换。"].exists, "提示是服务商那一组下面的脚注")
        waitUntil(
            item("agent.usage.openrouter", in: app), "label == 'OpenRouter · fixture/model-a:free · 今日剩余次数 37 / 50'",
            "OpenRouter 的对话摆模型与今天剩余的次数")
        XCTAssertFalse(item("agent.banner", in: app).exists, "Codex 连着就没有横幅")
        attachScreenshot("agent-new-light-standard")
    }

    @MainActor
    func testChoosingDeepSeekSwitchesTheUsageLineToTheBalance() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("agent.usage.openrouter", in: app).waitForExistence(timeout: 12))
        choose("DeepSeek", in: app.segmentedControls["agent.provider.choice"], of: app)

        let balance = item("agent.usage.balance", in: app)
        XCTAssertTrue(balance.waitForExistence(timeout: 10), "改选 DeepSeek 后立刻读余额，不用等一轮")
        XCTAssertEqual(balance.label, "余额 ¥18.79")
        waitUntilGone(item("agent.usage.openrouter", in: app), "OpenRouter 那一行换掉了")
        attachScreenshot("agent-new-deepseek-light-standard")

        choose("OpenRouter", in: app.segmentedControls["agent.provider.choice"], of: app)
        XCTAssertTrue(item("agent.usage.openrouter", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(item("agent.usage.balance", in: app).exists)
    }

    @MainActor
    func testNotesAreShownForDeepSeek() {
        let app = launch(.light, .standard, scenario: "notes")
        XCTAssertTrue(item("agent.usage.openrouter", in: app).waitForExistence(timeout: 12))
        choose("DeepSeek", in: app.segmentedControls["agent.provider.choice"], of: app)
        let note = item("agent.usage.note", in: app)
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["节假日数据还没有取到，峰谷价按工作日估算"].exists)
        attachScreenshot("agent-new-notes-light-standard")
    }

    @MainActor
    func testLowBalanceIsWrittenOut() {
        let app = launch(.light, .standard, scenario: "balance-low")
        XCTAssertTrue(item("agent.usage.openrouter", in: app).waitForExistence(timeout: 12))
        choose("DeepSeek", in: app.segmentedControls["agent.provider.choice"], of: app)
        let balance = item("agent.usage.balance", in: app)
        XCTAssertTrue(balance.waitForExistence(timeout: 10))
        XCTAssertEqual(balance.label, "余额 ¥0.00（不足）", "颜色之外文字自己说明不足")
        attachScreenshot("agent-balance-low-light-standard")
    }

    @MainActor
    func testBalanceReadFailureIsWrittenOut() {
        let app = launch(.light, .standard, scenario: "balance-failed")
        XCTAssertTrue(item("agent.usage.openrouter", in: app).waitForExistence(timeout: 12))
        choose("DeepSeek", in: app.segmentedControls["agent.provider.choice"], of: app)
        let reason = item("agent.usage.balance", in: app)
        XCTAssertTrue(reason.waitForExistence(timeout: 10))
        XCTAssertEqual(reason.label, "读取 DeepSeek 余额失败：连接超时", "读不到写原因，不写一个会错的数字")
    }

    @MainActor
    func testExhaustedQuotaIsWrittenOut() {
        let app = launch(.light, .standard, scenario: "quota-exhausted")
        waitUntil(
            item("agent.usage.openrouter", in: app),
            "label == 'OpenRouter · fixture/model-a:free · 今日剩余次数 0 / 50（已用完）'", "用完了要写出来")
        attachScreenshot("agent-quota-exhausted-light-standard")
    }

    @MainActor
    func testQuotaReadFailureIsWrittenOut() {
        let app = launch(.light, .standard, scenario: "quota-failed")
        waitUntil(
            item("agent.usage.openrouter", in: app),
            "label == 'OpenRouter · fixture/model-a:free · 读取 OpenRouter 剩余次数失败：连接超时'", "读不到写原因")
    }

    // MARK: Codex 服务的横幅

    @MainActor
    func testBannerWhenCodexIsNotConnected() {
        let app = launch(.dark, .standard, scenario: "disconnected")
        let banner = item("agent.banner", in: app)
        XCTAssertTrue(banner.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["没连上 Codex 服务"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "systemctl status onebox-codex"))
                .firstMatch.exists)
        let recheck = app.buttons["agent.banner.recheck"]
        XCTAssertTrue(recheck.exists)
        XCTAssertEqual(recheck.label, "重新检查")
        attachScreenshot("agent-banner-down-dark-standard")

        tapWhenSettled(recheck)
        XCTAssertTrue(item("agent.banner", in: app).waitForExistence(timeout: 5), "还是没连上，横幅照旧")
    }

    @MainActor
    func testBannerWhenCodexIsNotInstalled() {
        let app = launch(.light, .standard, scenario: "not-installed")
        XCTAssertTrue(item("agent.banner", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["服务器上还没装 Codex 服务"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "deploy/agent/install.sh")).firstMatch
                .exists)
        attachScreenshot("agent-banner-missing-light-standard")
    }

    // MARK: 会话列表

    @MainActor
    func testTheThreadListShowsEveryThread() {
        let app = launch(.light, .standard)
        openThreads(app)

        let running = item("agent.thread.fixture-thread-2", in: app)
        XCTAssertTrue(running.waitForExistence(timeout: 10))
        XCTAssertTrue(running.label.contains("写一个备份脚本"))
        XCTAssertTrue(running.label.contains("OpenRouter · 运行中"), "OpenRouter 的会话标出服务商，运行中写「运行中」")
        let idle = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(idle.label.contains("排查磁盘占用"))
        XCTAssertFalse(idle.label.contains("OpenRouter"), "DeepSeek 的会话不标服务商")
        XCTAssertFalse(idle.label.contains("运行中"))
        XCTAssertTrue(item("agent.thread.fixture-thread-3", in: app).label.contains("未命名会话"), "没有名字的会话有个称呼")
        XCTAssertTrue(item("agent.thread.fixture-thread-4", in: app).exists)
        XCTAssertTrue(app.buttons["agent.threads.more"].exists, "还有更早的会话")
        attachScreenshot("agent-threads-light-standard")
    }

    @MainActor
    func testThreadListShowsASkeletonWhileLoading() {
        let app = launch(.light, .standard, scenario: "threads-loading")
        openThreads(app)
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 5), "会话列表还没读回来时是骨架")
        XCTAssertGreaterThan(loading.frame.height, 60, "骨架有几行的高度，不是一行字")
        attachScreenshot("agent-threads-loading-light-standard")
    }

    @MainActor
    func testThreadListDark() {
        let app = launch(.dark, .standard)
        openThreads(app)
        XCTAssertTrue(item("agent.thread.fixture-thread-2", in: app).waitForExistence(timeout: 10))
        attachScreenshot("agent-threads-dark-standard")
    }

    @MainActor
    func testThreadListAccessibilityXL() {
        let app = launch(.light, .xl)
        openThreads(app)
        XCTAssertTrue(item("agent.thread.fixture-thread-2", in: app).waitForExistence(timeout: 10))
        attachScreenshot("agent-threads-light-xl")
    }

    @MainActor
    func testLoadingMoreAddsOlderThreads() {
        let app = launch(.light, .standard)
        openThreads(app)
        let more = app.buttons["agent.threads.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        tapWhenSettled(more)

        XCTAssertTrue(item("agent.thread.fixture-thread-5", in: app).waitForExistence(timeout: 10), "更早的会话接在后面")
        XCTAssertTrue(item("agent.thread.fixture-thread-6", in: app).exists)
        XCTAssertTrue(item("agent.thread.fixture-thread-1", in: app).exists, "翻页不能把已有的弄丢")
        XCTAssertTrue(waitForDisappearance(of: app.buttons["agent.threads.more"]), "没有更早的了，按钮收起")
        attachScreenshot("agent-threads-more-light-standard")
    }

    @MainActor
    func testSelectingAThreadClosesTheListAndShowsItsNameAndProvider() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-2", in: app))

        XCTAssertTrue(waitForDisappearance(of: item("agent.threads", in: app)), "选了会话，列表收起")
        let title = item("agent.title", in: app)
        waitUntil(title, "label == '写一个备份脚本'", "头上换成这个会话的名字")
        XCTAssertTrue(item("agent.provider", in: app).exists, "OpenRouter 的会话在头上标出服务商")
        XCTAssertTrue(item("agent.turn.fixture-turn-3", in: app).waitForExistence(timeout: 10), "这个会话的回合画出来了")
        XCTAssertFalse(item("agent.introCard", in: app).exists, "看已有会话时没有新会话的说明")
        XCTAssertTrue(item("agent.usage.openrouter", in: app).exists)
        attachScreenshot("agent-selected-light-standard")

        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-1", in: app))
        waitUntil(item("agent.title", in: app), "label == '排查磁盘占用'", "换一个会话，名字跟着换")
        waitUntilGone(item("agent.provider", in: app), "DeepSeek 的会话不标服务商")
        XCTAssertTrue(
            item("agent.usage.balance", in: app).waitForExistence(timeout: 10), "DeepSeek 的会话摆余额，不再摆 OpenRouter 的那一行")
        XCTAssertFalse(item("agent.usage.openrouter", in: app).exists)
    }

    @MainActor
    func testNewThreadInTheListGoesBackToTheIntro() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-1", in: app))
        waitUntil(item("agent.title", in: app), "label == '排查磁盘占用'", "先进了一个会话")

        openThreads(app)
        tapWhenSettled(app.buttons["agent.threads.new"])
        XCTAssertTrue(waitForDisappearance(of: item("agent.threads", in: app)))
        waitUntil(item("agent.title", in: app), "label == '新会话'", "回到写新会话")
        XCTAssertTrue(item("agent.introCard", in: app).exists)
    }

    @MainActor
    func testClosingTheListKeepsTheCurrentThread() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(app.buttons["agent.threads.close"])
        XCTAssertTrue(waitForDisappearance(of: item("agent.threads", in: app)))
        XCTAssertEqual(item("agent.title", in: app).label, "新会话")
    }

    @MainActor
    func testEmptyThreadList() {
        let app = launch(.light, .standard, scenario: "empty")
        openThreads(app)
        let empty = item("agent.threads.empty", in: app)
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        let sentence = app.staticTexts["还没有会话。发出第一句话，它就会出现在这里。"]
        XCTAssertTrue(sentence.exists)
        XCTAssertEqual(sentence.frame.midX, app.frame.midX, accuracy: 24, "没有会话是居中的空状态，不是左上角的一行灰字")
        XCTAssertGreaterThan(sentence.frame.minY, app.frame.height * 0.25, "它在弹层中间，不在顶上")
        XCTAssertFalse(app.buttons["agent.threads.more"].exists)
        attachScreenshot("agent-threads-empty-light-standard")
    }

    @MainActor
    func testThreadListReadFailureHasARetry() {
        let app = launch(.light, .standard, scenario: "error")
        openThreads(app)
        let failed = item("agent.threads.failed", in: app)
        XCTAssertTrue(failed.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["读取会话列表失败"].exists, "写服务器的原话")
        attachScreenshot("agent-threads-failed-light-standard")

        let retry = app.buttons["inlineAlert.retry"]
        XCTAssertTrue(retry.exists)
        tapWhenSettled(retry)
        XCTAssertTrue(item("agent.threads.failed", in: app).waitForExistence(timeout: 10), "还是读不到，仍是失败的样子")
    }

    // MARK: 改名

    @MainActor
    func testRenameFromTheSwipeActions() {
        let app = launch(.light, .standard)
        openThreads(app)
        let row = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        let rename = app.buttons["agent.thread.rename.fixture-thread-1"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5), "左划应当露出「重命名」")
        XCTAssertTrue(app.buttons["agent.thread.delete.fixture-thread-1"].exists, "也有「删除」")
        tapWhenSettled(rename)

        let field = app.textFields["agent.rename.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "排查磁盘占用", "输入框从现在的名字开始")
        let save = app.buttons["agent.rename.submit"]
        XCTAssertFalse(save.isEnabled, "没改动不能保存")

        replaceText(of: field, with: "renamed")
        XCTAssertTrue(save.isEnabled)
        attachScreenshot("agent-rename-light-standard")
        tapWhenSettled(save)

        XCTAssertTrue(waitForDisappearance(of: item("agent.rename", in: app)), "保存成功后弹层收起")
        waitUntil(row, "label CONTAINS '磁盘占用排查（已改名）'", "列表里换成服务器回的新名字")
    }

    @MainActor
    func testRenameFailureStaysInTheSheetAndKeepsTheText() {
        let app = launch(.light, .standard, scenario: "rename-error")
        openThreads(app)
        let row = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        tapWhenSettled(app.buttons["agent.thread.rename.fixture-thread-1"])

        let field = app.textFields["agent.rename.name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        replaceText(of: field, with: "renamed")
        tapWhenSettled(app.buttons["agent.rename.submit"])

        let failure = item("agent.rename.failure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "失败写在弹层里，提示会被弹层挡住")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "没连上 Codex 服务")).firstMatch.exists)
        XCTAssertEqual(field.value as? String, "renamed", "输入的内容留着，改一改还能再存")
        XCTAssertTrue(app.buttons["agent.rename.submit"].isEnabled)
        attachScreenshot("agent-rename-failure-light-standard")

        tapWhenSettled(app.buttons["agent.rename.cancel"])
        XCTAssertTrue(waitForDisappearance(of: item("agent.rename", in: app)))
        XCTAssertTrue(row.label.contains("排查磁盘占用"), "没存成，名字不变")
    }

    // MARK: 删除

    @MainActor
    func testSwipeDeleteAsksThenRemovesTheRow() {
        let app = launch(.light, .standard)
        openThreads(app)
        let row = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))

        row.swipeLeft()
        let delete = app.buttons["agent.thread.delete.fixture-thread-1"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "左划应当露出「删除」")
        tapWhenSettled(delete)

        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "删除前要有确认")
        XCTAssertTrue(row.exists, "还没确认，行不能先消失")
        XCTAssertTrue(alert.staticTexts["删除「排查磁盘占用」？"].exists, "确认框写明删的是哪个会话")
        XCTAssertTrue(alert.staticTexts["删除后无法恢复。"].exists)
        attachScreenshot("agent-delete-confirm-light-standard")
        alert.buttons["删除"].tap()

        XCTAssertTrue(waitForDisappearance(of: row), "删除成功后这一行应当消失")
        XCTAssertTrue(item("agent.thread.fixture-thread-2", in: app).exists, "别的行不受影响")
    }

    @MainActor
    func testCancellingTheDeleteKeepsTheRow() {
        let app = launch(.light, .standard)
        openThreads(app)
        let row = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        tapWhenSettled(app.buttons["agent.thread.delete.fixture-thread-1"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["取消"].tap()
        XCTAssertTrue(waitForDisappearance(of: alert))
        XCTAssertTrue(row.exists)
    }

    @MainActor
    func testDeleteFailureIsShownAtTheTopOfTheList() {
        let app = launch(.light, .standard, scenario: "delete-error")
        openThreads(app)
        let row = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        tapWhenSettled(app.buttons["agent.thread.delete.fixture-thread-1"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["删除"].tap()

        let failure = item("agent.threads.actionFailure", in: app)
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "失败写在列表上面，服务器的原话")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "没连上 Codex 服务")).firstMatch.exists)
        XCTAssertTrue(row.exists, "没删成，会话原地留着")
        attachScreenshot("agent-delete-failure-light-standard")
    }

    @MainActor
    func testDeletingTheCurrentThreadReturnsToANewSession() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-1", in: app))
        waitUntil(item("agent.title", in: app), "label == '排查磁盘占用'", "先进了这个会话")

        openThreads(app)
        let row = item("agent.thread.fixture-thread-1", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        tapWhenSettled(app.buttons["agent.thread.delete.fixture-thread-1"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["删除"].tap()
        XCTAssertTrue(waitForDisappearance(of: row))

        tapWhenSettled(app.buttons["agent.threads.close"])
        XCTAssertTrue(waitForDisappearance(of: item("agent.threads", in: app)))
        waitUntil(item("agent.title", in: app), "label == '新会话'", "删掉的正是正在看的会话，回到写新会话")
    }

    @MainActor
    func testDeletingAnotherThreadKeepsTheCurrentOne() {
        let app = launch(.light, .standard)
        openThreads(app)
        tapWhenSettled(item("agent.thread.fixture-thread-1", in: app))
        waitUntil(item("agent.title", in: app), "label == '排查磁盘占用'", "先进了这个会话")

        openThreads(app)
        let other = item("agent.thread.fixture-thread-3", in: app)
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        other.swipeLeft()
        tapWhenSettled(app.buttons["agent.thread.delete.fixture-thread-3"])
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["删除「未命名会话」？"].exists)
        alert.buttons["删除"].tap()
        XCTAssertTrue(waitForDisappearance(of: other))

        tapWhenSettled(app.buttons["agent.threads.close"])
        XCTAssertTrue(waitForDisappearance(of: item("agent.threads", in: app)))
        XCTAssertEqual(item("agent.title", in: app).label, "排查磁盘占用", "在列表里删别的会话，不把人从对话里拽出来")
    }

    // MARK: 字号与外观

    @MainActor
    func testNewSessionDark() {
        let app = launch(.dark, .standard)
        XCTAssertTrue(item("agent.usage.openrouter", in: app).waitForExistence(timeout: 12))
        attachScreenshot("agent-new-dark-standard")
    }

    @MainActor
    func testNewSessionAccessibilityXL() {
        let app = launch(.light, .xl)
        XCTAssertTrue(item("agent.title", in: app).waitForExistence(timeout: 12))
        XCTAssertTrue(app.navigationBars.firstMatch.buttons["agent.threads.open"].exists, "字号放大后「会话」仍在导航栏里")
        let composer = item("agent.composer", in: app)
        XCTAssertTrue(composer.exists)
        XCTAssertLessThan(composer.frame.height, app.frame.height * 0.45, "字号放大后输入条也不能把页面占满")
        for id in ["agent.composer.input", "agent.composer.allowWrite", "agent.composer.access"] {
            let element = item(id, in: app)
            XCTAssertTrue(element.exists, "\(id) 仍在")
            XCTAssertGreaterThanOrEqual(element.frame.minX, 0)
            XCTAssertLessThanOrEqual(element.frame.maxX, app.frame.width + 1, "\(id) 没有挤出屏幕")
        }
        attachScreenshot("agent-new-light-xl")
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("agent", appearance, size, scenario: scenario)
    }

    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    /// openThreads 点头上的「会话」按钮，等列表弹层出现。
    @MainActor
    private func openThreads(_ app: XCUIApplication) {
        tapWhenSettled(app.buttons["agent.threads.open"])
        XCTAssertTrue(item("agent.threads", in: app).waitForExistence(timeout: 10), "会话列表要弹出来")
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

    /// replaceText 点进输入框，删光原来的字，再敲新的。
    /// 第一下点在哪光标就落在哪，所以聚焦后再点一次输入框的最右边，把光标送到文字末尾。
    @MainActor
    private func replaceText(of field: XCUIElement, with text: String) {
        tapWhenSettled(field)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 5))
        field.typeText(text)
    }
}
