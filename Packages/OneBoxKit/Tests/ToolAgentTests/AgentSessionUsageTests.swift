import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 用量：对应 Web `useThreadSession.test.ts` 的 usage 一组。事件流里每条 `agent/usage` 带的是累计值，直接换上，不排队、不重画回合。
@MainActor
struct AgentSessionUsageTests {
    private let totalsA = makeTotals(100, 40, 20, 0.5)
    private let totalsB = makeTotals(300, 90, 70, 1.25)
    private let older = makeTotals(7, 3, 2, 0.01)

    @Test("打开之前没有任何用量")
    func hasUsedNothingBeforeAThreadIsOpened() {
        let h = SessionHarness()

        #expect(h.session.usage == .none)
    }

    @Test("快照里的用量原样显示：会话合计，和最新一页里各个回合的")
    func showsTheUsageInTheSnapshotAsIs() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(usage: AgentUsage(thread: totalsB, turns: ["a": totalsA])))

        #expect(h.session.usage.thread == totalsB)
        #expect(h.session.usage.turns == ["a": totalsA])
    }

    @Test("事件流里的用量把会话合计和该回合的都换成新的")
    func aUsageEventReplacesTheThreadTotalAndThatTurnsFigures() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(usage: AgentUsage(thread: totalsA, turns: ["a": totalsA])))

        h.push(h.ev("agent/usage", usageParams("a", thread: totalsB, turn: totalsB)))

        #expect(await eventually { h.session.usage.thread == totalsB })
        #expect(h.session.usage.turns == ["a": totalsB])
    }

    @Test("用量事件立刻生效，不等攒一批再画，也不动回合列表")
    func aUsageEventTakesEffectAtOnceAndLeavesTheTurnsAlone() async {
        let h = SessionHarness()
        await h.open()
        let turns = h.session.turns

        h.push(h.ev("agent/usage", usageParams("a", thread: totalsB, turn: totalsB)))

        #expect(await eventually { h.session.usage.thread == totalsB })
        #expect(h.clock.sleeperCount == 0)
        #expect(h.session.turns == turns)
    }

    @Test("新回合的用量事件加进去，别的回合的不变")
    func aUsageEventForANewTurnIsAddedAndTheOthersStay() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(usage: AgentUsage(thread: totalsA, turns: ["a": totalsA])))

        h.push(h.ev("agent/usage", usageParams("b", thread: totalsB, turn: older)))

        #expect(await eventually { h.session.usage.turns["b"] == older })
        #expect(h.session.usage.turns["a"] == totalsA)
    }

    @Test("读不懂的用量事件不改任何东西，但位置照样往前走：重连不会再要一遍")
    func aUsageEventItCannotReadChangesNothingButStillCountsAsSeen() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(usage: AgentUsage(thread: totalsA, turns: ["a": totalsA])))

        h.push(h.ev("agent/usage", ["turnId": "a", "thread": ["input": "很多"]], seq: 13))
        await h.dropStream()
        await h.clock.advance(by: .seconds(1))

        #expect(await eventually { h.events.count == 2 })
        #expect(h.events.opens[1].after == 13)
        #expect(h.session.usage == AgentUsage(thread: totalsA, turns: ["a": totalsA]))
    }

    @Test("用量事件也算看到过：重连从它之后接")
    func aUsageEventCountsAsSeenSoAReconnectContinuesAfterIt() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(seq: 10))

        h.push(h.ev("agent/usage", usageParams("a", thread: totalsB, turn: totalsB), seq: 12))
        await h.dropStream()
        await h.clock.advance(by: .seconds(1))

        #expect(await eventually { h.events.count == 2 })
        #expect(h.events.opens[1].after == 12)
    }

    @Test("重新取快照时，会话合计与最新一页的数字换成新的，往回翻出来的更早回合的数字留着")
    func aFreshSnapshotReplacesTheTotalsAndKeepsTheFiguresOfTheOlderTurnsAlreadyFetched() async {
        let h = SessionHarness()
        await h.open(
            makeSnapshot(
                turns: [rawTurn("b")], nextCursor: "c1",
                usage: AgentUsage(thread: totalsA, turns: ["b": totalsA])))
        h.api.turnsAnswer = {
            .success(
                AgentTurnsPage(
                    turns: [rawTurn("a")], nextCursor: "",
                    usage: AgentUsage(thread: .none, turns: ["a": self.older])))
        }
        await h.session.loadOlder()

        h.api.threadAnswer = {
            .success(
                makeSnapshot(
                    turns: [rawTurn("b")], nextCursor: "c2",
                    usage: AgentUsage(thread: self.totalsB, turns: ["b": self.totalsB])))
        }
        h.push(h.control("agent/reset"))
        #expect(await eventually { h.events.count == 2 })

        #expect(h.session.usage == AgentUsage(thread: totalsB, turns: ["a": older, "b": totalsB]))
    }

    @Test("翻出来的更早回合的数字补进去，不动会话合计，也不盖掉已有的")
    func olderTurnsFiguresAreAddedWithoutTouchingTheTotalOrWhatIsAlreadyThere() async {
        let h = SessionHarness()
        await h.open(
            makeSnapshot(
                nextCursor: "c1", usage: AgentUsage(thread: totalsB, turns: ["a": totalsA])))
        h.api.turnsAnswer = {
            .success(
                AgentTurnsPage(
                    turns: [rawTurn("z")], nextCursor: "",
                    usage: AgentUsage(thread: self.older, turns: ["z": self.older, "a": self.older])))
        }

        await h.session.loadOlder()

        #expect(h.session.usage == AgentUsage(thread: totalsB, turns: ["a": totalsA, "z": older]))
    }

    @Test("换会话时旧会话的用量立刻忘掉")
    func forgetsTheUsageOfTheOldThreadAtOnceWhenAnotherIsOpened() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(usage: AgentUsage(thread: totalsB, turns: ["a": totalsA])))
        h.api.threadHold.isOn = true

        let opening = Task { await h.session.open("t2") }
        #expect(await eventually { h.api.threadHold.count == 1 })

        #expect(h.session.usage == .none)
        h.api.threadHold.isOn = false
        h.api.threadHold.release()
        await opening.value
    }

    @Test("关掉之后到的用量事件不理")
    func ignoresAUsageEventThatArrivesAfterTheThreadWasClosed() async {
        let h = SessionHarness()
        await h.open(makeSnapshot(usage: AgentUsage(thread: totalsA, turns: ["a": totalsA])))

        h.session.close()
        h.push(h.ev("agent/usage", usageParams("a", thread: totalsB, turn: totalsB)))
        #expect(await eventually { h.events.isClosed(0) })

        #expect(h.session.usage.thread == totalsA)
    }
}
