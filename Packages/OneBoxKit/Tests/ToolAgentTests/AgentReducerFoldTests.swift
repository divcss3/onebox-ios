import Foundation
import OneBoxCore
import Testing

@testable import ToolAgent

/// 打开会话时把快照合成回合列表，以及收掉「服务器已经不跑了」的回合：对应 Web `reducer.test.ts` 的 `foldSnapshot` 与 `settleStale` 两组。
struct AgentReducerFoldTests {
    private func persisted(_ id: String, _ text: String, status: String = "completed") -> JSONValue {
        rawTurn(id, status: status, items: [userItem("\(id)-u", text)])
    }

    private func fold(
        turns: [JSONValue] = [], running: Bool = false, live: AgentLiveView? = nil
    ) -> [AgentTurn] {
        AgentReducer.foldSnapshot(makeSnapshot(turns: turns, running: running, live: live))
    }

    // MARK: foldSnapshot

    @Test("没有正在进行的回合时，就是已持久化的那些")
    func showsThePersistedTurnsWhenNothingIsLive() {
        #expect(fold(turns: [persisted("a", "一"), persisted("b", "二")]).map(\.id) == ["a", "b"])
    }

    @Test("正在进行的回合以事件为准重新搭，不信磁盘上只存了一半的那份")
    func rebuildsTheRunningTurnFromItsEventsInsteadOfTrustingAHalfSavedCopy() {
        let turns = fold(
            turns: [persisted("a", "一"), persisted("b", "二", status: "inProgress")], running: true,
            live: AgentLiveView(
                turnID: "b", partial: false,
                events: [
                    turnStarted("b"), itemCompleted("b", userItem("b-u", "二")), itemStarted("b", agentItem("b-a", "")),
                    agentDelta("b", "b-a", "回答中"),
                ]))

        #expect(turns.map(\.id) == ["a", "b"])
        #expect(turns[1].items == [.userMessage(id: "b-u", text: "二"), .agentMessage(id: "b-a", text: "回答中")])
    }

    @Test("事件从回合开头起时，磁盘上那份连同它多出来的残留一起不要，哪怕事件里没有回合的开始")
    func dropsTheSavedCopyWholeEvenWhenTheEventsHaveNoTurnStart() throws {
        let turns = fold(
            turns: [
                rawTurn("b", status: "inProgress", items: [userItem("b-u", "二"), agentItem("b-old", "只存在磁盘上的")])
            ], running: true,
            live: AgentLiveView(
                turnID: "b", partial: false,
                events: [itemStarted("b", userItem("b-u", "二")), agentDelta("b", "b-a", "回答中")]))

        #expect(try only(turns).items.map(\.id) == ["b-u", "b-a"])
    }

    @Test("事件只覆盖后半段时，接在已存的回合后面")
    func buildsOnTheSavedTurnWhenTheEventsOnlyCoverItsLaterPart() throws {
        let turns = fold(
            turns: [
                rawTurn("b", status: "inProgress", items: [userItem("b-u", "二"), agentItem("b-a1", "先说一句")])
            ], running: true,
            live: AgentLiveView(
                turnID: "b", partial: true,
                events: [itemStarted("b", agentItem("b-a2", "")), agentDelta("b", "b-a2", "再说一句")]))

        #expect(try only(turns).items.map(\.id) == ["b-u", "b-a1", "b-a2"])
        #expect(try only(turns).items.last?.text == "再说一句")
    }

    @Test("已存的历史里还没有的正在进行的回合，补在最后")
    func appendsALiveTurnTheSavedHistoryDoesNotHaveYet() {
        let turns = fold(
            turns: [persisted("a", "一")], running: true,
            live: AgentLiveView(
                turnID: "b", partial: false, events: [turnStarted("b"), itemCompleted("b", userItem("b-u", "二"))]))

        #expect(turns.map(\.id) == ["a", "b"])
    }

    @Test("服务器说没有回合在跑，列表里就不能还有进行中的")
    func doesNotLeaveATurnRunningThatTheServerSaysIsNot() throws {
        let turns = fold(turns: [persisted("a", "一", status: "inProgress")], running: false)

        #expect(try only(turns).status == .interrupted)
    }

    @Test("服务器说有回合在跑时，进行中的回合照旧")
    func leavesTheRunningTurnAloneWhileTheServerSaysOneIsRunning() throws {
        let turns = fold(turns: [persisted("a", "一", status: "inProgress")], running: true)

        #expect(try only(turns).status == .inProgress)
    }

    @Test("没有 id 的回合整理不出来，略过")
    func turnsWithoutAnIDAreSkipped() {
        #expect(fold(turns: [["status": "completed", "items": []], persisted("a", "一")]).map(\.id) == ["a"])
    }

    // MARK: settleStale

    private let running = AgentTurn(id: "b", status: .inProgress)
    private let done = AgentTurn(id: "a", status: .completed)

    @Test("服务器说没有在跑之后还停在进行中的回合，标成已中断")
    func marksATurnThatStaysInProgressAfterTheServerSaidNothingIsRunning() {
        #expect(
            AgentReducer.settleStale([done, running], running: false).map(\.status) == [.completed, .interrupted])
    }

    @Test("这样的回合里的步骤也一起停下，不让它们一直转")
    func stopsTheStepsOfSuchATurnToo() throws {
        var withCommand = running
        withCommand.items = [.command(AgentCommand(id: "c", command: "sleep 120", cwd: "/w", status: .inProgress))]

        let settled = AgentReducer.settleStale([withCommand], running: false)

        guard case .command(let command) = try only(settled).items[0] else { throw WrongItem(expected: "命令") }
        #expect(command.status == .interrupted)
    }

    @Test("服务器说有回合在跑时不动")
    func leavesItAloneWhileTheServerSaysATurnIsRunning() {
        #expect(AgentReducer.settleStale([done, running], running: true) == [done, running])
    }

    @Test("没什么可收的时候原样交回")
    func returnsTheSameListWhenThereIsNothingToSettle() {
        #expect(AgentReducer.settleStale([done], running: false) == [done])
    }
}
