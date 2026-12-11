import XCTest

/// Agent 对话界面与输入条的界面测试：夹具回放（`Fixtures/agent/`），不连真实服务器，更不会向真实的 Codex 发消息。
/// 默认夹具里 `fixture-thread-1` 是两个已完成的回合（命令、Markdown 回答、计划、改文件、工具调用、搜索），上面还有更早的一个回合；
/// `fixture-thread-2` 正在运行。`rich` 场景是 `fixture-thread-1` 换成更丰富的内容（被拒绝的命令、截断的输出、带差异的改文件、已停止与出错的回合，
/// 最后一个回合还在跑）；`send-busy`、`send-error`、`create-error` 是服务器拒绝发送与新建，`thread-gone` 是会话已经不在了，
/// `conversation-loading` 是读会话迟迟不回（看骨架）。
/// 发消息时夹具按请求体里的 `allow_write` 回不同的编号，所以回合标识能证明请求带对了「允许修改文件」。
final class AgentConversationTests: XCTestCase {
    /// indicatorFade 是滚动条在一次滚动之后淡出所需的时间（留了余量）：见 `drag`。
    private static let indicatorFade: TimeInterval = 1.8
    /// lastDragEnded 是上一次 `drag` 结束的时刻；一个测试里的拖动先后相接，所以按测试各记一份。
    private var lastDragEnded = Date.distantPast

    override func setUp() { continueAfterFailure = false }

    // MARK: 打开会话

    @MainActor
    func testOpeningAThreadShowsItsConversationFromTheLatest() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)

        let last = item("agent.item.fixture-item-13", in: app)
        waitUntil(last, "hittable == true", "打开后从最新的地方看起：最后一条回答在眼前", timeout: 10)
        XCTAssertTrue(item("agent.turn.fixture-turn-2", in: app).exists)
        XCTAssertTrue(item("agent.conversation.older", in: app).exists, "还有更早的回合，顶上有「更早的消息」")
        XCTAssertFalse(item("agent.introCard", in: app).exists, "看已有会话时没有新会话的说明")
        XCTAssertTrue(item("agent.composer", in: app).exists, "输入条贴在底部")

        let usage = item("agent.turn.usage", in: app)
        XCTAssertTrue(usage.exists)
        XCTAssertTrue(usage.label.contains("本轮"), "每一轮底下写这一轮用了多少 Token")
        attachScreenshot("agent-conversation-light-standard")
    }

    @MainActor
    func testOpeningAThreadShowsASkeletonWhileItLoads() {
        let app = launch(.light, .standard, scenario: "conversation-loading")
        openThread("fixture-thread-1", in: app)
        let loading = item("loadState.loading", in: app)
        XCTAssertTrue(loading.waitForExistence(timeout: 10), "会话还没读回来时是骨架")
        XCTAssertGreaterThan(loading.frame.height, 60, "骨架有几行的高度，不是一行字")
        XCTAssertTrue(item("agent.composer", in: app).exists, "读会话的时候输入条已经在了")
        attachScreenshot("agent-conversation-loading-light-standard")
    }

    @MainActor
    func testTheAnswerIsRenderedAsMarkdown() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let answer = item("agent.item.fixture-item-5", in: app)
        reveal(answer, in: app)
        XCTAssertTrue(staticText(containing: "根分区用了", in: app).exists, "粗体、行内代码、列表与表格都是原生视图，文字读得到")
        XCTAssertTrue(staticText(containing: "9.8G", in: app).exists)
        XCTAssertTrue(staticText(containing: "要继续往下查", in: app).exists)
        attachScreenshot("agent-markdown-light-standard")
    }

    @MainActor
    func testOpeningACrowdedThreadStillStartsAtTheLatest() {
        let app = launch(.light, .standard, scenario: "rich")
        openThread("fixture-thread-1", in: app)
        waitUntil(
            item("agent.turn.working", in: app), "hittable == true", "内容有好几屏，打开后仍在最新的地方：正在进行的回合在眼前",
            timeout: 12)
        let first = item("agent.item.fixture-rich-item-1", in: app)
        XCTAssertFalse(first.exists && first.isHittable, "最早的内容在屏幕之外")
    }

    // MARK: 折叠的步骤

    @MainActor
    func testACommandStepExpandsToShowTheCommandAndItsOutput() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let toggle = item("agent.item.fixture-item-3.toggle", in: app)
        reveal(toggle, in: app)

        XCTAssertTrue(toggle.label.contains("$ df -h /"), "标题是去掉 shell 包装的命令")
        XCTAssertTrue(toggle.label.contains("不到 1 秒"), "右边是用了多久")
        XCTAssertEqual(toggle.value as? String, "已折叠")
        XCTAssertFalse(item("agent.item.fixture-item-3.output", in: app).exists, "收起时输出不进视图")

        expand(toggle, in: app)
        XCTAssertTrue(item("agent.item.fixture-item-3.output", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("agent.item.fixture-item-3.command", in: app).exists, "展开后先是完整的命令")
        XCTAssertTrue(staticText(containing: "Filesystem", in: app).exists)
        attachScreenshot("agent-command-expanded-light-standard")

        tapWhenSettled(toggle)
        waitUntilGone(item("agent.item.fixture-item-3.output", in: app), "再点一下收起")
    }

    @MainActor
    func testAFailedCommandSaysItsExitCode() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let toggle = item("agent.item.fixture-item-9.toggle", in: app)
        reveal(toggle, in: app)
        XCTAssertTrue(toggle.label.contains("退出码 1"), "命令失败写退出码，不只靠颜色")
    }

    @MainActor
    func testReasoningPlanChangeToolSearchAndNoticeRows() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let reasoning = item("agent.item.fixture-item-2.toggle", in: app)
        reveal(reasoning, in: app)
        XCTAssertTrue(reasoning.label.contains("思考过程"))
        expand(reasoning, in: app)
        XCTAssertTrue(staticText(containing: "先看整体使用率", in: app).waitForExistence(timeout: 5), "展开读到思考的摘要")
        tapWhenSettled(reasoning)
        waitUntil(reasoning, "value == '已折叠'", "再点一下收起")

        let plan = item("agent.item.fixture-item-7", in: app)
        reveal(plan, in: app)
        XCTAssertTrue(app.staticTexts["计划"].exists, "计划是带标题的一块")
        XCTAssertTrue(staticText(containing: "列出可以清理的文件", in: app).exists)

        let change = item("agent.item.fixture-item-8.toggle", in: app)
        reveal(change, in: app)
        XCTAssertTrue(change.label.contains("新增 cleanup.sh"), "只改一个文件就写是哪个")
        expand(change, in: app)
        XCTAssertTrue(item("agent.item.fixture-item-8.diff.0", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(staticText(containing: "find /var/log", in: app).exists)

        let tool = item("agent.item.fixture-item-10", in: app)
        reveal(tool, in: app)
        XCTAssertTrue(staticText(containing: "调用 fixture/lookup", in: app).exists)
        XCTAssertTrue(staticText(containing: "搜索：find -mtime 参数的含义", in: app).exists)
        XCTAssertTrue(app.staticTexts["已整理对话上下文"].exists, "整理上下文是居中的一句提示")
        attachScreenshot("agent-rows-light-standard")
    }

    // MARK: 更早的消息

    @MainActor
    func testOlderMessagesAreLoadedAndTheViewStaysWhereItWas() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let older = item("agent.conversation.older", in: app)
        reveal(older, in: app)
        XCTAssertTrue(item("agent.turn.fixture-turn-1", in: app).exists)
        tapWhenSettled(older)

        XCTAssertTrue(item("agent.turn.fixture-turn-0", in: app).waitForExistence(timeout: 10), "更早的回合接在前面")
        XCTAssertTrue(waitForDisappearance(of: older), "没有更早的了，按钮收起")
        waitUntil(
            item("agent.item.fixture-item-1", in: app), "hittable == true", "原来的第一条消息仍在眼前，用户正在看的那一屏没被顶走")
        attachScreenshot("agent-older-light-standard")
    }

    // MARK: 丰富的内容

    @MainActor
    func testRichConversationShowsEveryKindOfStep() {
        let app = launch(.light, .standard, scenario: "rich")
        openThread("fixture-thread-1", in: app)

        let declined = item("agent.item.fixture-rich-item-3.toggle", in: app)
        reveal(declined, in: app)
        XCTAssertTrue(declined.label.contains("已拒绝"), "被拒绝的命令写明被拒绝")

        let multiline = item("agent.item.fixture-rich-item-4.toggle", in: app)
        reveal(multiline, in: app)
        XCTAssertTrue(multiline.label.contains("$ grep -rn 'version' . …"), "多行的命令只取第一行，后面加省略号")
        expand(multiline, in: app)
        let output = item("agent.item.fixture-rich-item-4.output", in: app)
        XCTAssertTrue(output.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["输出（太长，只留了最后一部分）"].exists, "输出被截过要写明")
        XCTAssertLessThanOrEqual(output.frame.height, 289, "输出框最高 288 点，再长在里面滚")
        reveal(output, in: app)
        attachScreenshot("agent-output-light-standard")

        let change = item("agent.item.fixture-rich-item-5.toggle", in: app)
        reveal(change, in: app)
        XCTAssertTrue(change.label.contains("修改了 2 个文件"))
        expand(change, in: app)
        XCTAssertTrue(item("agent.item.fixture-rich-item-5.diff.0", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(item("agent.item.fixture-rich-item-5.diff.1", in: app).exists)
        XCTAssertTrue(staticText(containing: "/srv/example-workdir/main.go", in: app).exists)
        reveal(item("agent.item.fixture-rich-item-5.diff.0", in: app), in: app)
        attachScreenshot("agent-diff-light-standard")

        let tool = item("agent.item.fixture-rich-item-6", in: app)
        reveal(tool, in: app)
        XCTAssertTrue(app.staticTexts["工具超时，没有收到回应"].exists, "工具调用失败写出原因")

        let stopped = item("agent.turn.stopped", in: app)
        reveal(stopped, in: app)
        XCTAssertEqual(stopped.label, "已停止")

        let failed = item("agent.turn.failed", in: app)
        reveal(failed, in: app)
        XCTAssertTrue(failed.label.contains("模型服务返回了错误：额度已用完"), "出错的回合写服务器的原话")
        attachScreenshot("agent-failed-light-standard")
    }

    @MainActor
    func testRichConversationDark() {
        let app = launch(.dark, .standard, scenario: "rich")
        openThread("fixture-thread-1", in: app)
        let change = item("agent.item.fixture-rich-item-5.toggle", in: app)
        reveal(change, in: app)
        expand(change, in: app)
        let diff = item("agent.item.fixture-rich-item-5.diff.0", in: app)
        XCTAssertTrue(diff.waitForExistence(timeout: 5))
        reveal(diff, in: app)
        attachScreenshot("agent-diff-dark-standard")

        let failed = item("agent.turn.failed", in: app)
        reveal(failed, in: app)
        attachScreenshot("agent-failed-dark-standard")
    }

    @MainActor
    func testConversationAccessibilityXL() {
        let app = launch(.light, .xl)
        openThread("fixture-thread-1", in: app)
        waitUntil(
            item("agent.item.fixture-item-13", in: app), "hittable == true", "放大字号后也从最新的地方看起", timeout: 12)
        attachScreenshot("agent-conversation-light-xl")
        let toggle = item("agent.item.fixture-item-9.toggle", in: app)
        reveal(toggle, in: app)
        expand(toggle, in: app)
        attachScreenshot("agent-step-light-xl")
    }

    // MARK: 跟着最新的内容

    @MainActor
    func testScrollToBottomButtonShowsWhileReadingARunningReply() {
        let app = launch(.light, .standard, scenario: "rich")
        openThread("fixture-thread-1", in: app)
        let working = item("agent.turn.working", in: app)
        waitUntil(working, "hittable == true", "先停在最新的地方", timeout: 12)
        XCTAssertFalse(app.buttons["agent.scrollToBottom"].exists, "贴着底部时不需要它")

        for _ in 0..<3 { app.swipeDown(velocity: .slow) }
        let button = app.buttons["agent.scrollToBottom"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "往上翻着读、新内容又在来时，右下角有「回到底部」")
        XCTAssertEqual(button.label, "回到底部")
        XCTAssertLessThanOrEqual(button.frame.width, 64, "悬浮的是只有图标的圆钮，不是带字的长条")
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        attachScreenshot("agent-scroll-to-bottom-light-standard")

        tapWhenSettled(button)
        XCTAssertTrue(waitForDisappearance(of: button), "回到底部后按钮收起")
        waitUntil(working, "hittable == true", "回到了最新的地方")
    }

    // MARK: 正在运行的会话

    @MainActor
    func testARunningThreadShowsItsWorkAndOffersStop() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-2", in: app)

        let working = item("agent.turn.working", in: app)
        XCTAssertTrue(working.waitForExistence(timeout: 10), "回合在跑：Agent 正在工作…")
        XCTAssertEqual(working.label, "Agent 正在工作…")
        let command = item("agent.item.fixture-item-23.toggle", in: app)
        reveal(command, in: app)
        XCTAssertTrue(command.label.contains("$ lsblk -o NAME,SIZE,MOUNTPOINT"))
        XCTAssertTrue(staticText(containing: "我先看看有哪些盘", in: app).exists, "回答是事件流里一点点长出来的")

        XCTAssertFalse(app.buttons["agent.composer.send"].exists, "回合在跑时发送换成停止")
        let stop = app.buttons["agent.composer.stop"]
        XCTAssertTrue(stop.exists)
        XCTAssertEqual(stop.label, "停止")
        attachScreenshot("agent-running-light-standard")

        tapWhenSettled(stop)
        waitUntil(stop, "value != '正在处理'", "停止请求发出去之后按钮不再转圈", timeout: 10)
        XCTAssertFalse(app.descendants(matching: .any)["toast.error"].exists, "停止成功不弹错误")
    }

    // MARK: 输入条的版式

    @MainActor
    func testSendIsARoundButtonOnTheFieldsRow() {
        let app = launch(.light, .standard)
        let input = item("agent.composer.input", in: app)
        XCTAssertTrue(input.waitForExistence(timeout: 12))
        let send = app.buttons["agent.composer.send"]
        XCTAssertTrue(send.exists)
        XCTAssertEqual(send.label, "发送")
        XCTAssertLessThan(send.frame.minY, input.frame.maxY, "发送在输入框这一行的右边，不是下面另起一行")
        XCTAssertGreaterThan(send.frame.minX, input.frame.midX)
        XCTAssertLessThanOrEqual(send.frame.width, 56, "只有图标的圆钮，不是带字的长条")
        XCTAssertGreaterThanOrEqual(send.frame.height, 44, "热区不小于 44 pt")
    }

    @MainActor
    func testWriteAccessRowKeepsItsStatusUnderTheLabel() {
        let app = launch(.light, .standard)
        let toggle = app.switches["agent.composer.allowWrite"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 12))
        let access = item("agent.composer.access", in: app)
        XCTAssertTrue(access.exists)
        XCTAssertLessThan(access.frame.minY, toggle.frame.maxY, "现在的权限写在「允许修改文件」这一行里，不是下面另起一行")
        XCTAssertLessThan(access.frame.maxX, toggle.frame.minX, "文字在开关的左边")
        let composer = item("agent.composer", in: app)
        XCTAssertLessThan(composer.frame.height, 140, "输入条要矮：对话才有地方看")
        attachScreenshot("agent-composer-light-standard")
    }

    @MainActor
    func testComposerStopIsARoundButtonToo() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-2", in: app)
        let stop = app.buttons["agent.composer.stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        XCTAssertEqual(stop.label, "停止")
        XCTAssertLessThanOrEqual(stop.frame.width, 56, "停止与发送占同一个位置，同样是圆钮")
        XCTAssertGreaterThanOrEqual(stop.frame.height, 44)
        let input = item("agent.composer.input", in: app)
        XCTAssertLessThan(stop.frame.minY, input.frame.maxY, "和输入框在同一行")
    }

    // MARK: 发消息

    @MainActor
    func testSendingToAnOpenThreadIsReadOnlyByDefault() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let send = app.buttons["agent.composer.send"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertFalse(send.isEnabled, "没写字不能发")
        XCTAssertEqual(item("agent.composer.access", in: app).label, "只读：不能改文件，命令也不能联网", "默认只读，写成字")

        type("再看看内存", into: app)
        XCTAssertTrue(send.isEnabled)
        tapWhenSettled(send)

        XCTAssertTrue(
            item("agent.turn.fixture-turn-next", in: app).waitForExistence(timeout: 10), "没开写权限：夹具回的是普通编号")
        XCTAssertFalse(item("agent.turn.fixture-turn-write", in: app).exists)
        XCTAssertTrue(app.staticTexts["再看看内存"].exists, "发出去的话先放在对话里")
        XCTAssertFalse(
            ((item("agent.composer.input", in: app).value as? String) ?? "").contains("再看看内存"), "发出去之后输入框清空")
        XCTAssertTrue(app.buttons["agent.composer.stop"].waitForExistence(timeout: 5), "回合开始了，发送换成停止")
        attachScreenshot("agent-sent-light-standard")
    }

    @MainActor
    func testSendingWithWriteAccessSaysSoAndAsksForIt() {
        let app = launch(.light, .standard)
        openThread("fixture-thread-1", in: app)
        let toggle = app.switches["agent.composer.allowWrite"]
        tapSwitch(toggle)
        waitUntil(toggle, "value == '1'", "点一下「允许修改文件」就开了")
        XCTAssertEqual(
            item("agent.composer.access", in: app).label, "已开启：可以修改这台服务器上的文件", "开着时写成字，不只靠颜色")
        attachScreenshot("agent-write-access-light-standard")

        type("清理一下日志", into: app)
        tapWhenSettled(app.buttons["agent.composer.send"])
        XCTAssertTrue(
            item("agent.turn.fixture-turn-write", in: app).waitForExistence(timeout: 10),
            "请求体里带着 allow_write：夹具回的是带写权限的编号")
        XCTAssertFalse(item("agent.turn.fixture-turn-next", in: app).exists)
    }

    @MainActor
    func testNewThreadIsCreatedAndOpened() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("agent.introCard", in: app).waitForExistence(timeout: 12))
        type("看一下磁盘占用最高的目录", into: app)
        tapWhenSettled(app.buttons["agent.composer.send"])

        waitUntil(item("agent.title", in: app), "label == '新的会话'", "建好会话后进到它里面，头上是它的名字", timeout: 10)
        XCTAssertTrue(item("agent.turn.fixture-turn-new", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(item("agent.provider", in: app).exists, "默认 OpenRouter，头上标出")
        XCTAssertFalse(item("agent.introCard", in: app).exists)
        XCTAssertFalse(
            ((item("agent.composer.input", in: app).value as? String) ?? "").contains("看一下磁盘占用最高的目录"), "发出去之后输入框清空")
        attachScreenshot("agent-created-light-standard")
    }

    @MainActor
    func testNewThreadWithWriteAccessAsksForIt() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("agent.introCard", in: app).waitForExistence(timeout: 12))
        tapSwitch(app.switches["agent.composer.allowWrite"])
        type("把日志目录清理一下", into: app)
        tapWhenSettled(app.buttons["agent.composer.send"])
        waitUntil(item("agent.title", in: app), "label == '允许修改文件的会话'", "新建会话时也带着 allow_write", timeout: 10)
    }

    @MainActor
    func testNewThreadWithDeepSeekAsksForIt() {
        let app = launch(.light, .standard)
        XCTAssertTrue(item("agent.introCard", in: app).waitForExistence(timeout: 12))
        choose("DeepSeek", in: app.segmentedControls["agent.provider.choice"], of: app)
        type("你好", into: app)
        tapWhenSettled(app.buttons["agent.composer.send"])
        waitUntil(item("agent.title", in: app), "label == 'DeepSeek 的新会话'", "新建会话时带着选中的服务商", timeout: 10)
        XCTAssertFalse(item("agent.provider", in: app).exists, "DeepSeek 的会话不标服务商")
    }

    // MARK: 暂时不能发

    @MainActor
    func testTheComposerIsBlockedWhenCodexIsDown() {
        let app = launch(.dark, .standard, scenario: "disconnected")
        let blocked = item("agent.composer.blocked", in: app)
        XCTAssertTrue(blocked.waitForExistence(timeout: 12))
        XCTAssertEqual(blocked.label, "没连上 Codex 服务，暂时不能发消息")
        type("看看磁盘", into: app)
        XCTAssertFalse(app.buttons["agent.composer.send"].isEnabled, "挡住时不能发")
        XCTAssertEqual(item("agent.composer.input", in: app).value as? String, "看看磁盘", "写好的字仍留着")
        attachScreenshot("agent-blocked-dark-standard")
    }

    @MainActor
    func testTheComposerExplainsAProviderThatIsNotReady() {
        let app = launch(.light, .standard, scenario: "provider-not-ready")
        let blocked = item("agent.composer.blocked", in: app)
        XCTAssertTrue(blocked.waitForExistence(timeout: 12))
        XCTAssertEqual(blocked.label, "「系统管理」里还没有设置 OpenRouter 的 API Key 和模型，填好之后再试", "写服务器给的原因")
        attachScreenshot("agent-provider-not-ready-light-standard")

        choose("DeepSeek", in: app.segmentedControls["agent.provider.choice"], of: app)
        waitUntilGone(blocked, "换成能用的服务商就放开", timeout: 10)
    }

    // MARK: 失败

    @MainActor
    func testARefusedSendKeepsWhatWasTyped() {
        let app = launch(.light, .standard, scenario: "send-busy")
        openThread("fixture-thread-1", in: app)
        type("继续", into: app)
        tapWhenSettled(app.buttons["agent.composer.send"])

        XCTAssertTrue(
            waitForToast("error", containing: "上一条还没回复完，可以先点「停止」", in: app), "服务器的原话弹成提示")
        XCTAssertEqual(item("agent.composer.input", in: app).value as? String, "继续", "没发出去，写好的字留着")
        XCTAssertTrue(app.buttons["agent.composer.send"].isEnabled, "改一改还能再发")
        XCTAssertFalse(item("agent.turn.fixture-turn-next", in: app).exists, "没发出去就不放进对话")
        attachScreenshot("agent-send-busy-light-standard")
    }

    @MainActor
    func testANewThreadThatCouldNotBeCreatedStaysOnTheNewPage() {
        let app = launch(.light, .standard, scenario: "create-error")
        XCTAssertTrue(item("agent.introCard", in: app).waitForExistence(timeout: 12))
        type("你好", into: app)
        tapWhenSettled(app.buttons["agent.composer.send"])
        XCTAssertTrue(waitForToast("error", containing: "没连上 Codex 服务", in: app))
        XCTAssertTrue(item("agent.introCard", in: app).exists, "没建成，仍在写新会话")
        XCTAssertEqual(item("agent.composer.input", in: app).value as? String, "你好")
        XCTAssertEqual(item("agent.title", in: app).label, "新会话")
    }

    @MainActor
    func testAThreadThatIsGoneOffersANewOne() {
        let app = launch(.light, .standard, scenario: "thread-gone")
        openThread("fixture-thread-1", in: app)
        let gone = item("agent.conversation.gone", in: app)
        XCTAssertTrue(gone.waitForExistence(timeout: 10))
        XCTAssertTrue(gone.label.contains("会话不存在"))
        attachScreenshot("agent-gone-light-standard")

        tapWhenSettled(app.buttons["agent.conversation.leave"])
        waitUntil(item("agent.title", in: app), "label == '新会话'", "回到写新会话")
        XCTAssertTrue(item("agent.introCard", in: app).exists)
    }

    // MARK: 辅助

    @MainActor
    private func launch(
        _ appearance: FixtureAppearance, _ size: FixtureTextSize, scenario: String? = nil
    ) -> XCUIApplication {
        launchTool("agent", appearance, size, scenario: scenario)
    }

    /// item 按无障碍标识找元素；同一个标识出现在好几处（每个回合都有用量行）时取第一个。
    @MainActor
    private func item(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// staticText 找文字里含 `text` 的静态文本。
    @MainActor
    private func staticText(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// openThread 从「会话」列表里点开一个会话，等列表收起。
    @MainActor
    private func openThread(_ id: String, in app: XCUIApplication) {
        tapWhenSettled(app.buttons["agent.threads.open"])
        tapWhenSettled(item("agent.thread.\(id)", in: app))
        XCTAssertTrue(waitForDisappearance(of: item("agent.threads", in: app)), "选了会话，列表收起")
    }

    /// type 点进输入条敲字。
    @MainActor
    private func type(_ text: String, into app: XCUIApplication) {
        let input = item("agent.composer.input", in: app)
        tapWhenSettled(input)
        input.typeText(text)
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

    /// expand 点开一张折叠的卡片，并确认它真的展开了（折叠行的旁白读「已展开」）；没展开时留一张截图，方便看是点歪了还是别的原因。
    @MainActor
    private func expand(_ toggle: XCUIElement, in app: XCUIApplication) {
        tapWhenSettled(toggle)
        let expanded = NSPredicate(format: "value == '已展开'")
        let result = XCTWaiter().wait(for: [expectation(for: expanded, evaluatedWith: toggle)], timeout: 5)
        if result != .completed { attachScreenshot("agent-debug-not-expanded") }
        XCTAssertEqual(result, .completed, "点了折叠行就展开：\(toggle)")
    }

    /// tapSwitch 点开关本身：一行是「名字在左、开关在右」，点正中会落在名字上，所以点最右边。
    @MainActor
    private func tapSwitch(_ toggle: XCUIElement) {
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "开关要先出现")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    /// reveal 拖动页面，直到元素完整地落在「导航栏之下、输入条之上」的空档里：系统认为点得到（`isHittable`）的元素可能正藏在输入条后面，
    /// 点下去会被滚走。每次按元素离空档中线的距离拖，不会像整屏滑动那样在小空档（输入条很高的无障碍字号）里来回冲过头。
    /// 比空档还高的元素（长输出框）只要中心落在空档里就算。
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, attempts: Int = 24) {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "要找的元素得先出现：\(element)")
        let composer = item("agent.composer", in: app)
        for _ in 0..<attempts {
            let top = app.frame.height * 0.14
            let bottom = composer.exists ? composer.frame.minY : app.frame.maxY
            let frame = element.frame
            let fits = frame.minY >= top && frame.maxY <= bottom - 4
            let tall = frame.height > bottom - top && frame.midY >= top && frame.midY <= bottom
            if (fits || tall) && element.isHittable { return }
            let band = bottom - top
            let travel = max(-band * 0.7, min(band * 0.7, frame.midY - (top + bottom) / 2))
            drag(contentUpBy: travel, between: top, and: bottom, in: app)
        }
        let gap = "空档 \(app.frame.height * 0.14)…\(composer.exists ? composer.frame.minY : app.frame.maxY)"
        XCTAssertTrue(
            element.isHittable, "拖了 \(attempts) 次还没出现在眼前：\(element)；位置 \(element.frame)，\(gap)")
    }

    /// drag 把手指按在页面最右边的空白边上（那里没有卡片，也没有里面自己会滚的输出框；最左边是系统的边缘返回手势）拖一段，拖完停一会儿不放手，免得带出惯性。
    /// `travel` 为正是内容往上走。
    /// 最右边也是滚动条的位置：滚动之后它会亮着约一秒才淡出，亮着时按在它的滑块上拖，是在拖滚动条，页面会被甩到另一头（连着拖两次就来回甩）。
    /// 所以上一次拖完要等它淡出才拖下一次。
    @MainActor
    private func drag(contentUpBy travel: CGFloat, between top: CGFloat, and bottom: CGFloat, in app: XCUIApplication) {
        let middle = (top + bottom) / 2
        let height = app.frame.height
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: (middle + travel / 2) / height))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: (middle - travel / 2) / height))
        let wait = Self.indicatorFade - Date().timeIntervalSince(lastDragEnded)
        if wait > 0 { Thread.sleep(forTimeInterval: wait) }
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        lastDragEnded = Date()
    }
}
