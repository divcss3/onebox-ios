import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 发消息、停止、改名与往前翻页：逐条对应 Web `useThreadSession.test.ts` 的 sending、stopping、renaming、older turns 各组。
/// 发消息的请求只发给假接口；任何测试都不会向真实的 Codex 发消息。
@MainActor
struct AgentSessionActionTests {
    private typealias StartCall = ScriptedSessionAPI.StartCall

    private func runningSnapshot() -> AgentSnapshot {
        makeSnapshot(
            running: true,
            live: AgentLiveView(turnID: "b", partial: false, events: [turnStarted("b")]))
    }

    private func page(_ turns: [JSONValue], next: String = "", usage: AgentUsage = .none) -> AgentTurnsPage {
        AgentTurnsPage(turns: turns, nextCursor: next, usage: usage)
    }

    // MARK: 发消息

    @Test("发出消息，并马上显示用户的这一回合，不等服务器的第一条事件")
    func sendsTheMessageAndShowsTheUsersTurnAtOnce() async {
        let h = SessionHarness()
        await h.open()

        let sent = await h.session.send("再看看内存")

        #expect(sent)
        #expect(h.api.startCalls == [StartCall(id: "t1", text: "再看看内存", allowWrite: false)])
        #expect(h.session.turns.map(\.id) == ["a", "b"])
        #expect(texts(h.session.turns) == ["一", "回答一", "再看看内存"])
        #expect(h.session.running)
        #expect(!h.session.sending)
    }

    @Test("不明说就不让 Agent 改文件：「允许修改文件」默认关")
    func saysTheAgentMayNotChangeFilesUnlessTheCallerSaysItMay() async {
        let h = SessionHarness()
        await h.open()

        _ = await h.session.send("只看看")

        #expect(h.api.startCalls == [StartCall(id: "t1", text: "只看看", allowWrite: false)])
    }

    @Test("调用方明说这条消息可以改文件时，原样带给服务器")
    func passesItOnWhenTheCallerSaysTheAgentMayChangeFilesForThisMessage() async {
        let h = SessionHarness()
        await h.open()

        _ = await h.session.send("改一下", allowWrite: true)

        #expect(h.api.startCalls == [StartCall(id: "t1", text: "改一下", allowWrite: true)])
    }

    @Test("服务器自己的事件随后到达时，不会把这一回合显示两遍")
    func doesNotShowTheTurnTwiceWhenTheServersOwnEventsThenArrive() async {
        let h = SessionHarness()
        await h.open()
        _ = await h.session.send("再看看内存")

        await h.deliver(
            h.ev("turn/started", ["turn": ["id": "b", "status": "inProgress", "items": []]]),
            h.ev("item/started", ["turnId": "b", "item": userItem("b-u", "再看看内存")]))
        await h.flush()

        #expect(h.session.turns.map(\.id) == ["a", "b"])
        #expect(texts(h.session.turns) == ["一", "回答一", "再看看内存"])
    }

    @Test("服务器的事件比请求的回复先到时，也不会把回合加两遍")
    func doesNotAddTheTurnTwiceWhenTheServersEventsCameBeforeTheReplyToTheRequest() async {
        let h = SessionHarness()
        await h.open()
        h.api.startHold.isOn = true
        let sending = Task { await h.session.send("再看看内存") }
        #expect(await eventually { h.api.startHold.count == 1 })

        await h.deliver(h.ev("turn/started", ["turn": ["id": "b", "status": "inProgress", "items": []]]))
        await h.flush()
        h.api.startHold.isOn = false
        h.api.startHold.release()
        _ = await sending.value

        #expect(h.session.turns.map(\.id) == ["a", "b"])
    }

    @Test("服务器关于这条消息的事件还排着队没画时，也不把用户的消息显示两遍")
    func doesNotShowTheUsersMessageTwiceWhenTheServersEventsForItAreStillWaitingToBeDrawn() async {
        let h = SessionHarness()
        await h.open()
        h.api.startHold.isOn = true
        let sending = Task { await h.session.send("再看看内存") }
        #expect(await eventually { h.api.startHold.count == 1 })

        await h.deliver(h.ev("item/started", ["turnId": "b", "item": userItem("b-u", "再看看内存")]))
        h.api.startHold.isOn = false
        h.api.startHold.release()
        _ = await sending.value

        #expect(texts(h.session.turns) == ["一", "回答一", "再看看内存"])
    }

    @Test("服务器拒绝时说失败、什么也不显示，页面好保住用户输入的内容；服务器的原话弹成提示")
    func reportsFailureAndShowsNothingWhenTheServerRefuses() async {
        let h = SessionHarness()
        await h.open()
        h.api.startAnswer = { .failure(ApiError(status: 409, message: "上一条还没回复完")) }

        let sent = await h.session.send("再看看内存")

        #expect(!sent)
        #expect(h.session.turns.map(\.id) == ["a"])
        #expect(!h.session.sending)
        #expect(h.toasts.toasts.map(\.message) == ["上一条还没回复完"])
        #expect(h.toasts.toasts.first?.kind == .error)
    }

    @Test("被门禁挡下（请先登录）不弹提示：认证流程会接手")
    func aGateRefusalIsNotToasted() async {
        let h = SessionHarness()
        await h.open()
        h.api.startAnswer = { .failure(ApiError(status: 401, message: Messages.gateRefused)) }

        #expect(await h.session.send("x") == false)
        #expect(h.toasts.toasts.isEmpty)
    }

    @Test("回合在跑时不发，也不去问服务器")
    func refusesToSendWhileATurnIsRunningWithoutAskingTheServer() async {
        let h = SessionHarness()
        await h.open(runningSnapshot())

        #expect(await h.session.send("x") == false)
        #expect(h.api.startCalls.isEmpty)
    }

    @Test("同一刻连按两次只发一条")
    func doesNotSendTwiceWhenTheKeyIsHitTwiceInARow() async {
        let h = SessionHarness()
        await h.open()
        h.api.startHold.isOn = true
        let first = Task { await h.session.send("一次") }
        #expect(await eventually { h.api.startHold.count == 1 })
        #expect(h.session.sending)

        #expect(await h.session.send("一次") == false)
        h.api.startHold.isOn = false
        h.api.startHold.release()
        _ = await first.value

        #expect(h.api.startCalls.count == 1)
        #expect(!h.session.sending)
    }

    @Test("没有打开会话时什么也不做")
    func doesNothingWithoutAThread() async {
        let h = SessionHarness()

        #expect(await h.session.send("x") == false)
        #expect(h.api.startCalls.isEmpty)
    }

    @Test("用户已经离开的会话，不往里加回合，也不卡住「发送中」")
    func doesNotAddTheTurnToAThreadTheUserHasAlreadyLeft() async {
        let h = SessionHarness()
        await h.open()
        h.api.startHold.isOn = true
        let sending = Task { await h.session.send("x") }
        #expect(await eventually { h.api.startHold.count == 1 })

        h.api.threadAnswer = { .success(makeSnapshot(turns: [])) }
        await h.session.open("t2")
        h.api.startHold.isOn = false
        h.api.startHold.release()
        _ = await sending.value

        #expect(h.session.turns.isEmpty)
        #expect(!h.session.sending)
    }

    @Test("发送途中服务器让从头来（重取快照）：回合照样放进去，发送状态也不会卡住")
    func aRefreshWhileSendingStillShowsTheTurnAndDoesNotLeaveSendingStuck() async {
        let h = SessionHarness()
        await h.open()
        h.api.startHold.isOn = true
        let sending = Task { await h.session.send("再看看内存") }
        #expect(await eventually { h.api.startHold.count == 1 })

        h.push(h.control("agent/reset"))
        #expect(await eventually { h.events.count == 2 })
        h.api.startHold.isOn = false
        h.api.startHold.release()
        _ = await sending.value

        #expect(h.session.turns.map(\.id) == ["a", "b"])
        #expect(!h.session.sending)
    }

    // MARK: 停止

    @Test("请服务器中断当前会话里正在进行的回合")
    func asksTheServerToInterruptTheCurrentThread() async {
        let h = SessionHarness()
        await h.open()

        await h.session.interrupt()

        #expect(h.api.interruptCalls == ["t1"])
        #expect(h.toasts.toasts.isEmpty)
    }

    @Test("服务器拒绝也不出错，原话弹成提示")
    func survivesTheServerRefusingAndSaysItsWords() async {
        let h = SessionHarness()
        await h.open()
        h.api.interruptAnswer = { .failure(ApiError(status: 409, message: "现在没有正在进行的回复")) }

        await h.session.interrupt()

        #expect(h.toasts.toasts.map(\.message) == ["现在没有正在进行的回复"])
    }

    @Test("没有打开会话时停止什么也不做")
    func interruptingWithoutAThreadDoesNothing() async {
        let h = SessionHarness()

        await h.session.interrupt()

        #expect(h.api.interruptCalls.isEmpty)
    }

    // MARK: 改名

    @Test("正在看的会话显示新名字，别的都不变")
    func showsTheNewNameForTheOpenThreadAndNothingElseChanges() async {
        let h = SessionHarness()
        await h.open()
        let turns = h.session.turns

        h.session.retitle("清理日志")

        #expect(h.session.thread?.id == "t1")
        #expect(h.session.thread?.title == "清理日志")
        #expect(h.session.turns == turns)
    }

    @Test("没有打开会话时改名什么也不做")
    func retitlingWithoutAThreadDoesNothing() {
        let h = SessionHarness()

        h.session.retitle("清理日志")

        #expect(h.session.thread == nil)
    }

    @Test("新名字不会带到下一个打开的会话")
    func doesNotCarryTheNewNameOverToTheNextThreadThatOpens() async {
        let h = SessionHarness()
        await h.open()
        h.session.retitle("清理日志")

        h.api.threadAnswer = { .success(makeSnapshot(thread: makeThread(id: "t2", title: "另一个"))) }
        await h.session.open("t2")

        #expect(h.session.thread?.title == "另一个")
    }

    // MARK: 更早的回合

    @Test("更早的回合放在已有的前面，游标往回移")
    func putsTheEarlierTurnsBeforeTheOnesShownAndMovesTheCursorBack() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: "c1"))
        h.api.turnsAnswer = { .success(self.page([rawTurn("z", items: [userItem("z-u", "最早")])], next: "c0")) }

        await h.session.loadOlder()

        #expect(h.api.turnsCalls == [ScriptedSessionAPI.TurnsCall(id: "t1", cursor: "c1")])
        #expect(h.session.turns.map(\.id) == ["z", "a"])
        #expect(h.session.hasOlder)

        h.api.turnsAnswer = { .success(self.page([])) }
        await h.session.loadOlder()
        #expect(!h.session.hasOlder)
    }

    @Test("没有更早的就什么也不做")
    func loadingOlderDoesNothingWhenThereIsNothingOlder() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: ""))

        await h.session.loadOlder()

        #expect(h.api.turnsCalls.isEmpty)
    }

    @Test("同一刻只翻一页")
    func doesNotAskTwiceAtOnce() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: "c1"))
        h.api.turnsHold.isOn = true
        let first = Task { await h.session.loadOlder() }
        #expect(await eventually { h.api.turnsHold.count == 1 })
        #expect(h.session.loadingOlder)

        await h.session.loadOlder()
        h.api.turnsHold.isOn = false
        h.api.turnsHold.release()
        await first.value

        #expect(h.api.turnsCalls.count == 1)
        #expect(!h.session.loadingOlder)
    }

    @Test("翻出来的一页与已有的重叠时，同一个回合不显示两遍")
    func doesNotShowATurnTwiceIfThePageOverlapsWhatIsAlreadyThere() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: "c1"))
        h.api.turnsAnswer = { .success(self.page([rawTurn("a")])) }

        await h.session.loadOlder()

        #expect(h.session.turns.map(\.id) == ["a"])
        #expect(texts(h.session.turns) == ["一", "回答一"])
    }

    @Test("翻页失败说明原因，用户可以用同一个游标再试")
    func saysWhyItCouldNotAndLetsTheUserTryAgainWithTheSameCursor() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: "c1"))
        h.api.turnsAnswers = [.failure(ApiError(status: 503, message: "没连上 Codex 服务"))]

        await h.session.loadOlder()
        #expect(h.session.olderError == "没连上 Codex 服务")
        #expect(h.session.hasOlder)
        #expect(!h.session.loadingOlder)

        h.api.turnsAnswer = { .success(self.page([])) }
        await h.session.loadOlder()
        #expect(h.session.olderError == "")
        #expect(h.api.turnsCalls.last == ScriptedSessionAPI.TurnsCall(id: "t1", cursor: "c1"))
    }

    @Test("用户中途换了会话，迟到的答案丢掉")
    func dropsTheAnswerWhenTheUserMovedToAnotherThreadMeanwhile() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: "c1"))
        h.api.turnsHold.isOn = true
        h.api.turnsAnswer = { .success(self.page([rawTurn("z")])) }
        let older = Task { await h.session.loadOlder() }
        #expect(await eventually { h.api.turnsHold.count == 1 })

        h.api.threadAnswer = { .success(makeSnapshot(turns: [])) }
        await h.session.open("t2")
        h.api.turnsHold.isOn = false
        h.api.turnsHold.release()
        await older.value

        #expect(h.session.turns.isEmpty)
        #expect(!h.session.loadingOlder)
    }

    @Test("翻页途中服务器让从头来（重取快照）：翻出来的回合照样接上")
    func aRefreshWhileLoadingOlderTurnsStillLandsThePage() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(nextCursor: "c1"))
        h.api.turnsHold.isOn = true
        h.api.turnsAnswer = { .success(self.page([rawTurn("z", items: [userItem("z-u", "最早")])])) }
        let older = Task { await h.session.loadOlder() }
        #expect(await eventually { h.api.turnsHold.count == 1 })

        h.push(h.control("agent/reset"))
        #expect(await eventually { h.events.count == 2 })
        h.api.turnsHold.isOn = false
        h.api.turnsHold.release()
        await older.value

        #expect(h.session.turns.map(\.id) == ["z", "a"])
        #expect(!h.session.loadingOlder)
    }
}
