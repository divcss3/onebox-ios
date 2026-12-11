import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 页面总管对齐 Web 的 `AgentView.vue`：写新会话时服务商是选中的（默认 OpenRouter），看已有会话时以列表为准、再退到打开时取到的会话；
/// 「允许修改文件」默认关；账户读数跟着当前对话的服务商走；只有删掉的正是正在看的会话才回到写新会话；
/// 发消息时写新会话先建会话再进去看，看已有会话就发给它。
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AgentPageModelTests {
    private let toasts = ToastCenter()
    private let harness = SessionHarness()

    private func make(_ api: ScriptedAgentAPI, clock: ManualClock = ManualClock()) -> AgentPageModel {
        AgentPageModel(api: api, session: harness.session, toasts: toasts, clock: clock)
    }

    /// open 让页面去看一个会话并等它打开完；快照里的会话与用量由调用方定。
    private func open(
        _ page: AgentPageModel, _ id: String, snapshotThread: AgentThread? = nil, usage: AgentUsageTotals? = nil
    ) async {
        let thread = snapshotThread ?? makeThread(id: id, provider: .deepseek)
        let snapshot = makeSnapshot(
            thread: thread, usage: usage.map { AgentUsage(thread: $0, turns: [:]) } ?? .none)
        harness.api.threadAnswer = { .success(snapshot) }
        page.select(id)
        await page.settleOpening()
    }

    /// loaded 造一个已经读过状态与会话列表的页面。
    private func loaded(
        _ api: ScriptedAgentAPI,
        threads: [AgentThread] = [
            makeThread(id: "a", title: "甲", provider: .deepseek),
            makeThread(id: "b", title: "乙", provider: .openrouter),
        ]
    ) async -> AgentPageModel {
        api.threadsAnswer = { _ in .success(threadPage(threads)) }
        let page = make(api)
        await page.status.load()
        await page.list.load()
        return page
    }

    // MARK: 起点

    @Test("起点：写新会话，服务商是 OpenRouter，「允许修改文件」关着，头上写「新会话」")
    func defaults() {
        let page = make(ScriptedAgentAPI())
        #expect(page.selectedID == nil)
        #expect(page.provider == .openrouter)
        #expect(page.activeProvider == .openrouter)
        #expect(!page.allowWrite)
        #expect(page.title == "新会话")
        #expect(page.opened == nil)
        #expect(page.threadUsage == nil)
        #expect(page.blockedReason.isEmpty)
        #expect(harness.session.phase == .idle)
    }

    @Test("选服务商只改写新会话用的那一家")
    func choosingAProvider() {
        let page = make(ScriptedAgentAPI())
        page.choose(provider: .deepseek)
        #expect(page.provider == .deepseek)
        #expect(page.activeProvider == .deepseek)
    }

    // MARK: 当前对话用哪家

    @Test("看已有会话：以列表里的为准，哪怕写新会话时选的是另一家")
    func theListDecides() async {
        let page = await loaded(ScriptedAgentAPI())
        page.choose(provider: .openrouter)
        page.select("a")
        #expect(page.activeProvider == .deepseek)
        page.select("b")
        #expect(page.activeProvider == .openrouter)
    }

    @Test("会话不在已加载的几页里：退到打开时取到的会话；都不知道就是 nil")
    func fallsBackToTheOpenedThread() async {
        let page = await loaded(ScriptedAgentAPI())
        harness.api.threadHold.isOn = true
        harness.api.threadAnswer = {
            .success(makeSnapshot(thread: makeThread(id: "old", title: "很早的会话", provider: .deepseek)))
        }
        page.select("old")
        #expect(await eventually { harness.api.threadHold.count == 1 })
        #expect(page.activeProvider == nil)
        harness.api.threadHold.release()
        await page.settleOpening()
        #expect(page.activeProvider == .deepseek)
        #expect(page.opened?.id == "old")
    }

    @Test("打开读到的是别的会话（上一个留下的）：不能拿来认当前这个")
    func anotherThreadIsNotUsed() async {
        let page = await loaded(ScriptedAgentAPI())
        await open(page, "old", snapshotThread: makeThread(id: "other", provider: .openrouter))
        #expect(page.opened == nil)
        #expect(page.activeProvider == nil)
    }

    @Test("头上的名字：新会话、列表里的名字（别处改了名字它先知道）、打开时取到的名字、都不知道时叫「会话」")
    func titles() async {
        let page = await loaded(ScriptedAgentAPI())
        #expect(page.title == "新会话")
        page.select("a")
        await page.settleOpening()
        #expect(page.title == "甲")
        page.list.retitle("a", to: "甲（新）")
        #expect(page.title == "甲（新）")
        harness.api.threadHold.isOn = true
        harness.api.threadAnswer = { .success(makeSnapshot(thread: makeThread(id: "old", title: "很早的会话"))) }
        page.select("old")
        #expect(await eventually { harness.api.threadHold.count == 1 })
        #expect(page.title == "会话")
        harness.api.threadHold.release()
        await page.settleOpening()
        #expect(page.title == "很早的会话")
    }

    @Test("没有名字的会话叫「未命名会话」")
    func untitledThread() async {
        let page = await loaded(ScriptedAgentAPI(), threads: [makeThread(id: "a", title: "")])
        page.select("a")
        #expect(page.title == "未命名会话")
    }

    @Test("select 同一个会话是空操作；换会话清掉上一个会话的打开状态与用量；startNew 同样，并把会话放下")
    func selectingResetsTheOpenedState() async {
        let page = await loaded(ScriptedAgentAPI())
        await open(page, "a", usage: makeTotals(1, 0, 1, 0))
        #expect(harness.api.threadCalls == ["a"])

        page.select("a")
        #expect(harness.api.threadCalls == ["a"])
        #expect(page.opened != nil)
        #expect(page.threadUsage != nil)

        harness.api.threadHold.isOn = true
        harness.api.threadAnswer = { .success(makeSnapshot(thread: makeThread(id: "b"))) }
        page.select("b")
        // 点下去的那一刻，会话模型里留着的还是 a 的东西：不能算成 b 的。
        #expect(page.opened == nil)
        #expect(page.threadUsage == nil)
        #expect(await eventually { harness.api.threadHold.count == 1 })
        #expect(page.opened == nil)
        harness.api.threadHold.release()
        await page.settleOpening()
        #expect(page.opened?.id == "b")

        page.startNew()
        #expect(page.selectedID == nil)
        #expect(page.opened == nil)
        #expect(page.threadUsage == nil)
        #expect(harness.session.phase == .idle)
    }

    @Test("选一个会话就去打开它；打开失败时页面仍在这个会话上，对话区给出重试")
    func selectingOpensTheSession() async {
        let page = await loaded(ScriptedAgentAPI())
        harness.api.threadAnswer = { .failure(makeApiError(503, "没连上 Codex 服务")) }
        page.select("a")
        await page.settleOpening()
        #expect(page.selectedID == "a")
        #expect(harness.session.phase == .failed)

        harness.api.threadAnswer = { .success(makeSnapshot(thread: makeThread(id: "a"))) }
        page.reopen()
        await page.settleOpening()
        #expect(harness.session.phase == .ready)
        #expect(harness.api.threadCalls == ["a", "a"])
    }

    @Test("打开期间换了会话：晚到的旧答案不改服务商")
    func aStaleOpenDoesNotSwitchTheProvider() async {
        let page = await loaded(ScriptedAgentAPI())
        harness.api.threadHold.isOn = true
        // 两个会话都不在已加载的几页里，服务商只能靠打开时取到的快照认。
        harness.api.threadAnswers = [
            .success(makeSnapshot(thread: makeThread(id: "old-1", provider: .openrouter))),
            .success(makeSnapshot(thread: makeThread(id: "old-2", provider: .deepseek))),
        ]
        page.select("old-1")
        #expect(await eventually { harness.api.threadHold.count == 1 })
        page.select("old-2")
        #expect(await eventually { harness.api.threadHold.count == 2 })
        // 旧的先回来，新的后回来：旧答案不能改了页面。
        harness.api.threadHold.releaseFirst()
        harness.api.threadHold.release()
        await page.settleOpening()
        #expect(page.selectedID == "old-2")
        #expect(page.opened?.id == "old-2")
        #expect(page.activeProvider == .deepseek)
    }

    // MARK: 状态带来的东西

    @Test("服务商的情况、OpenRouter 的模型、提醒都取自 Codex 服务的状态；没读到状态时都是空的")
    func derivedFromTheStatus() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(notes: ["费用设置有误"])) }
        let page = make(api)
        #expect(page.providerInfo == nil)
        #expect(page.openRouterModel.isEmpty)
        #expect(page.notes.isEmpty)

        await page.status.load()
        #expect(page.openRouterModel == "fixture/model-a:free")
        #expect(page.notes == ["费用设置有误"])
        #expect(page.providerInfo?.id == .openrouter)
        page.choose(provider: .deepseek)
        #expect(page.providerInfo?.id == .deepseek)
    }

    @Test("OpenRouter 没配好：状态里 ready 为假，模型是空的")
    func openRouterNotReady() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(providers: makeProviders(openRouterReady: false))) }
        let page = make(api)
        await page.status.load()
        #expect(page.providerInfo?.ready == false)
        #expect(page.openRouterModel.isEmpty)
    }

    // MARK: 用量那一行摆不摆

    @Test("摆不摆用量：OpenRouter 的对话总要摆；其余有本会话的用量、余额或提醒才摆")
    func showsUsage() async {
        let api = ScriptedAgentAPI()
        let page = make(api)
        #expect(page.showsUsage)  // 写新会话，默认 OpenRouter

        page.choose(provider: .deepseek)
        #expect(!page.showsUsage)

        await open(page, "a", usage: makeTotals(1, 0, 1, 0))
        #expect(page.showsUsage)
        page.startNew()
        page.choose(provider: .deepseek)
        #expect(!page.showsUsage)

        await page.account.loadBalance()
        #expect(page.showsUsage)
    }

    @Test("DeepSeek 的对话有提醒时也要摆")
    func notesShowTheUsageLine() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(notes: ["节假日数据还没有取到"])) }
        let page = make(api)
        page.choose(provider: .deepseek)
        #expect(!page.showsUsage)
        await page.status.load()
        #expect(page.showsUsage)
    }

    @Test("用量摘要：OpenRouter 的对话写「OpenRouter · 模型」加剩余次数；DeepSeek 的写本会话的数字与余额")
    func theSummaryFollowsTheProvider() async {
        let api = ScriptedAgentAPI()
        let page = make(api)
        await page.status.load()
        await page.account.loadQuota()
        await page.account.loadBalance()

        #expect(page.usageSummary.identity == "OpenRouter · fixture/model-a:free")
        #expect(page.usageSummary.quota?.text == "今日剩余次数 37 / 50")

        page.choose(provider: .deepseek)
        await page.account.loadBalance()
        await open(page, "a", usage: makeTotals(8000, 6000, 1, 0.5))
        #expect(!page.usageSummary.isOpenRouter)
        #expect(page.usageSummary.figures.map(\.id) == ["tokens", "hit", "cost"])
        #expect(page.usageSummary.balance?.text == "余额 ¥18.79")
    }

    // MARK: 账户读数跟着服务商走

    @Test("起点是写新会话、默认 OpenRouter：只读剩余次数，不读余额；改选 DeepSeek 后余额立刻读")
    func accountFollowsTheChosenProvider() async {
        let api = ScriptedAgentAPI()
        let page = make(api)
        page.start()
        #expect(await eventually { api.quotaCalls == 1 })
        #expect(api.balanceCalls == 0)

        page.choose(provider: .deepseek)
        #expect(await eventually { api.balanceCalls == 1 })
        page.pause()
    }

    @Test("看一个还不知道服务商的会话：两样都读；列表回来、知道是 DeepSeek 之后，剩余次数不再读")
    func accountFollowsTheListOnceKnown() async {
        let api = ScriptedAgentAPI()
        api.threadsAnswer = { _ in .success(threadPage([makeThread(id: "a", provider: .deepseek)])) }
        let page = make(api)
        page.select("a")
        // 先把列表拦在半路：它回来之前还不知道是谁的，两样都该读。
        api.threadsHold.isOn = true
        page.start()
        #expect(await eventually { api.balanceCalls == 1 && api.quotaCalls == 1 && api.threadsHold.count == 1 })
        #expect(page.activeProvider == nil)

        api.threadsHold.release()
        #expect(await eventually { page.list.state == .ready })
        #expect(page.activeProvider == .deepseek)

        await page.account.refresh()
        #expect(api.balanceCalls == 2)
        #expect(api.quotaCalls == 1)
        page.pause()
    }

    // MARK: 删除

    @Test("删掉正在看的会话：回到写新会话，会话放下")
    func removingTheSelectedThreadLeavesIt() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a")
        #expect(await page.remove("a"))
        #expect(page.selectedID == nil)
        #expect(page.list.threads.map(\.id) == ["b"])
        #expect(harness.session.phase == .idle)
    }

    @Test("在列表里删别的会话：不把人从对话里拽出来")
    func removingAnotherThreadStays() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        page.select("a")
        #expect(await page.remove("b"))
        #expect(page.selectedID == "a")
    }

    @Test("删除失败：仍在原来的会话里")
    func aFailedRemovalStays() async {
        let api = ScriptedAgentAPI()
        api.removeAnswer = { _ in .failure(makeApiError(503, "没连上 Codex 服务")) }
        let page = await loaded(api)
        page.select("a")
        #expect(await page.remove("a") == false)
        #expect(page.selectedID == "a")
        #expect(page.list.actionFailure == "没连上 Codex 服务")
    }

    // MARK: 改名

    @Test("改名保存后：列表里的名字、对话头上的名字都跟着变；打开时取到的会话同样")
    func renamingUpdatesEverywhere() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a", snapshotThread: makeThread(id: "a", title: "甲", provider: .deepseek))

        let rename = page.makeRenameModel(for: makeThread(id: "a", title: "甲", provider: .deepseek))
        rename.draft = "甲（新）"
        #expect(await rename.save())

        #expect(page.list.threads.first { $0.id == "a" }?.title == "甲（新）")
        #expect(page.title == "甲（新）")
        #expect(page.opened?.title == "甲（新）")
        #expect(api.writes == [.rename(id: "a", title: "甲（新）")])
    }

    // MARK: 发消息

    @Test("写新会话时发送：建会话（带选中的服务商与「允许修改文件」）、放进列表、进去看，返回 true")
    func submittingCreatesAThread() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        page.choose(provider: .deepseek)
        page.allowWrite = true
        harness.api.threadAnswer = {
            .success(makeSnapshot(thread: makeThread(id: "fixture-thread-new", title: "新的会话", provider: .deepseek)))
        }

        #expect(await page.submit("看看磁盘"))
        #expect(api.writes == [.create(text: "看看磁盘", provider: .deepseek, allowWrite: true)])
        #expect(page.list.threads.first?.id == "fixture-thread-new")
        #expect(page.selectedID == "fixture-thread-new")
        await page.settleOpening()
        #expect(harness.session.phase == .ready)
        #expect(harness.api.startCalls.isEmpty)
    }

    @Test("建会话被拒绝：返回 false，服务器的原话弹成提示，留在写新会话")
    func aFailedCreationStaysOnTheNewPage() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        api.createAnswer = { .failure(makeApiError(409, "OpenRouter 还没有配置")) }

        #expect(await page.submit("你好") == false)
        #expect(toasts.toasts.map(\.message) == ["OpenRouter 还没有配置"])
        #expect(page.selectedID == nil)
        #expect(page.list.threads.map(\.id) == ["a", "b"])
    }

    @Test("建会话期间再点一次发送：只建一个会话")
    func creatingOnlyOnce() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        api.writeHold.isOn = true
        let first = Task { await page.submit("第一次") }
        #expect(await eventually { api.writeHold.count == 1 })

        #expect(await page.submit("第二次") == false)
        api.writeHold.release()
        #expect(await first.value)
        #expect(api.writes == [.create(text: "第一次", provider: .openrouter, allowWrite: false)])
        #expect(toasts.toasts.isEmpty)
    }

    @Test("请求被取消不是失败：不弹提示")
    func aCancelledCreationIsQuiet() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        api.throwsCancellation = true
        #expect(await page.submit("你好") == false)
        #expect(toasts.toasts.isEmpty)
    }

    @Test("看已有会话时发送：发给它，带当前的「允许修改文件」；不新建会话")
    func submittingToAnOpenThread() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a")
        page.allowWrite = true
        harness.api.startAnswer = { .success(AgentStartedTurn(turnID: "b")) }

        #expect(await page.submit("继续"))
        #expect(harness.api.startCalls == [.init(id: "a", text: "继续", allowWrite: true)])
        #expect(api.writes.isEmpty)
    }

    @Test("发送被服务器拒绝（上一条没回复完）：返回 false，提示弹出，输入框里的字由调用方保住")
    func aRefusedSendReturnsFalse() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a")
        harness.api.startAnswer = { .failure(makeApiError(409, "上一条还没回复完")) }

        #expect(await page.submit("继续") == false)
        #expect(harness.toasts.toasts.map(\.message) == ["上一条还没回复完"])
    }

    @Test("停止：转给会话")
    func stopForwards() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a")
        await page.stop()
        #expect(harness.api.interruptCalls == ["a"])
    }

    // MARK: 暂时不能发的原因

    @Test("Codex 服务没连上：挡住发送，写明原因")
    func blockedWhenCodexIsDown() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(connected: false)) }
        let page = make(api)
        #expect(page.blockedReason.isEmpty)
        await page.status.load()
        #expect(page.blockedReason == AgentMessages.codexDownBlocked)
    }

    @Test("正在看的会话事件流里说 Codex 断了：同样挡住；回到写新会话就放开（事件流断开后没人会告诉我们它回来了）")
    func blockedWhenTheStreamSaysDown() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a")
        #expect(page.blockedReason.isEmpty)

        harness.push(harness.control("agent/connection", ["connected": false]))
        #expect(await eventually { !harness.session.codexUp })
        #expect(page.blockedReason == AgentMessages.codexDownBlocked)

        page.startNew()
        #expect(page.blockedReason.isEmpty)
    }

    @Test("当前对话的服务商还不能用（OpenRouter 的 Key 与模型没填）：写明服务器给的原因；换成能用的就放开")
    func blockedWhenTheProviderIsNotReady() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = { .success(makeStatus(providers: makeProviders(openRouterReady: false))) }
        let page = make(api)
        await page.status.load()
        #expect(page.blockedReason == "还没有设置 OpenRouter 的 API Key")
        page.choose(provider: .deepseek)
        #expect(page.blockedReason.isEmpty)
    }

    @Test("Codex 没连上与服务商没配好同时存在：先说 Codex 没连上")
    func codexDownWinsOverTheProvider() async {
        let api = ScriptedAgentAPI()
        api.statusAnswer = {
            .success(makeStatus(connected: false, providers: makeProviders(openRouterReady: false)))
        }
        let page = make(api)
        await page.status.load()
        #expect(page.blockedReason == AgentMessages.codexDownBlocked)
    }

    // MARK: 回合开始与结束

    @Test("回合开始：列表立刻重读（运行中与排序都变了）；结束：列表与余额、剩余次数都重读")
    func runningChangesRefresh() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        let before = api.threadCalls.count

        await page.runningChanged(to: true)
        #expect(api.threadCalls.count == before + 1)
        #expect(api.balanceCalls == 0)
        #expect(api.quotaCalls == 0)

        await page.runningChanged(to: false)
        #expect(api.threadCalls.count == before + 2)
        #expect(api.quotaCalls == 1)
    }

    // MARK: 轮询

    @Test("refresh 把状态、列表与账户读数都读一遍并等读完")
    func refreshReadsEverything() async {
        let api = ScriptedAgentAPI()
        let page = make(api)
        page.choose(provider: .deepseek)
        await page.refresh()
        #expect(api.statusCalls == 1)
        #expect(api.threadCalls.count == 1)
        #expect(api.balanceCalls == 1)
        #expect(page.status.status != nil)
        #expect(page.list.state == .ready)
    }

    @Test("进后台三样都歇着，回前台立刻各补读一次")
    func pauseAndResume() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let page = make(api, clock: clock)
        page.start()
        #expect(await eventually { api.statusCalls == 1 && api.threadCalls.count == 1 && api.quotaCalls == 1 })
        #expect(await clock.waitForSleepers(3))

        page.pause()
        await clock.advance(by: .seconds(600))
        #expect(api.statusCalls == 1)
        #expect(api.threadCalls.count == 1)
        page.resume()
        #expect(await eventually { api.statusCalls == 2 && api.threadCalls.count == 2 && api.quotaCalls == 2 })
        page.pause()
    }

    @Test("进后台时看着的会话也歇着（事件流断开），回前台立刻重新取一次快照")
    func theSessionPausesToo() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        await open(page, "a")
        #expect(harness.events.count == 1)

        page.pause()
        #expect(harness.events.isClosed(0))
        page.resume()
        #expect(await eventually { harness.api.threadCalls.count == 2 })
        page.pause()
    }
}
