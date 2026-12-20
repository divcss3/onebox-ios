import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 页面总管对齐 Web 的 `AgentView.vue`：「允许修改文件」默认关；只有删掉的正是正在看的会话才回到写新会话；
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
        let thread = snapshotThread ?? makeThread(id: id)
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
            makeThread(id: "a", title: "甲"),
            makeThread(id: "b", title: "乙"),
        ]
    ) async -> AgentPageModel {
        api.threadsAnswer = { _ in .success(threadPage(threads)) }
        let page = make(api)
        await page.status.load()
        await page.list.load()
        return page
    }

    // MARK: 起点

    @Test("起点：写新会话，「允许修改文件」关着，头上写「新会话」")
    func defaults() {
        let page = make(ScriptedAgentAPI())
        #expect(page.selectedID == nil)
        #expect(!page.allowWrite)
        #expect(page.title == "新会话")
        #expect(page.opened == nil)
        #expect(page.threadUsage == nil)
        #expect(page.blockedReason.isEmpty)
        #expect(harness.session.phase == .idle)
    }

    @Test("打开读到的是别的会话（上一个留下的）：不能拿来认当前这个")
    func anotherThreadIsNotUsed() async {
        let page = await loaded(ScriptedAgentAPI())
        await open(page, "old", snapshotThread: makeThread(id: "other"))
        #expect(page.opened == nil)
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
        await open(page, "a", usage: makeTotals(1, 0, 1))
        #expect(harness.api.threadCalls == ["a"])

        page.select("a")
        #expect(harness.api.threadCalls == ["a"])
        #expect(page.opened != nil)
        #expect(page.threadUsage != nil)

        harness.api.threadHold.isOn = true
        harness.api.threadAnswer = { .success(makeSnapshot(thread: makeThread(id: "b"))) }
        page.select("b")
        #expect(page.opened == nil)
        #expect(page.threadUsage == nil)
        #expect(await eventually { harness.api.threadHold.count == 1 })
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

    // MARK: 用量那一行摆不摆

    @Test("摆不摆用量：有本会话的用量才摆，写新会话不摆")
    func showsUsage() async {
        let api = ScriptedAgentAPI()
        let page = make(api)
        #expect(!page.showsUsage)

        await open(page, "a", usage: makeTotals(1, 0, 1))
        #expect(page.showsUsage)
        page.startNew()
        #expect(!page.showsUsage)
    }

    @Test("用量摘要：本会话的 Token 与缓存命中")
    func theSummary() async {
        let page = make(ScriptedAgentAPI())
        await open(page, "a", usage: makeTotals(8000, 6000, 1))
        #expect(page.usageSummary.figures.map(\.id) == ["tokens", "hit"])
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
        await open(page, "a", snapshotThread: makeThread(id: "a", title: "甲"))

        let rename = page.makeRenameModel(for: makeThread(id: "a", title: "甲"))
        rename.draft = "甲（新）"
        #expect(await rename.save())

        #expect(page.list.threads.first { $0.id == "a" }?.title == "甲（新）")
        #expect(page.title == "甲（新）")
        #expect(page.opened?.title == "甲（新）")
        #expect(api.writes == [.rename(id: "a", title: "甲（新）")])
    }

    // MARK: 发消息

    @Test("写新会话时发送：建会话（带「允许修改文件」）、放进列表、进去看，返回 true")
    func submittingCreatesAThread() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        page.allowWrite = true
        harness.api.threadAnswer = {
            .success(makeSnapshot(thread: makeThread(id: "fixture-thread-new", title: "新的会话")))
        }

        #expect(await page.submit("看看磁盘"))
        #expect(api.writes == [.create(text: "看看磁盘", allowWrite: true)])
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
        api.createAnswer = { .failure(makeApiError(409, "还没有配置")) }

        #expect(await page.submit("你好") == false)
        #expect(toasts.toasts.map(\.message) == ["还没有配置"])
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
        #expect(api.writes == [.create(text: "第一次", allowWrite: false)])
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

    // MARK: 回合开始与结束

    @Test("回合开始与结束：列表都立刻重读（运行中与排序都变了）")
    func runningChangesRefresh() async {
        let api = ScriptedAgentAPI()
        let page = await loaded(api)
        let before = api.threadCalls.count
        await page.runningChanged(to: true)
        #expect(api.threadCalls.count == before + 1)
        await page.runningChanged(to: false)
        #expect(api.threadCalls.count == before + 2)
    }

    // MARK: 轮询

    @Test("refresh 把状态与列表都读一遍并等读完")
    func refreshReadsEverything() async {
        let api = ScriptedAgentAPI()
        let page = make(api)
        await page.refresh()
        #expect(api.statusCalls == 1)
        #expect(api.threadCalls.count == 1)
        #expect(page.status.status != nil)
        #expect(page.list.state == .ready)
    }

    @Test("进后台歇着，回前台立刻各补读一次")
    func pauseAndResume() async {
        let clock = ManualClock()
        let api = ScriptedAgentAPI()
        let page = make(api, clock: clock)
        page.start()
        #expect(await eventually { api.statusCalls == 1 && api.threadCalls.count == 1 })
        #expect(await clock.waitForSleepers(2))

        page.pause()
        await clock.advance(by: .seconds(600))
        #expect(api.statusCalls == 1)
        #expect(api.threadCalls.count == 1)
        page.resume()
        #expect(await eventually { api.statusCalls == 2 && api.threadCalls.count == 2 })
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
