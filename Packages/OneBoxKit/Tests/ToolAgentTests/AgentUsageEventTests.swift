import Foundation
import OneBoxCore
import Testing

@testable import ToolAgent

/// 事件流里的 `agent/usage`：数字不对就当没收到，页面上的数字宁可慢一步也不能显示成乱码。
struct AgentUsageEventTests {
    private func totals(
        _ input: JSONValue = 1000, _ cached: JSONValue = 800, _ output: JSONValue = 50, _ cost: JSONValue = 0.002
    )
        -> JSONValue
    {
        ["input": input, "cached": cached, "output": output, "cost": cost]
    }

    @Test("读出会话与回合最新的累计")
    func readsTheLatestTotalsOfTheThreadAndTheTurn() {
        let event = AgentUsageEvent.parse(["turnId": "a", "thread": totals(), "turn": totals(600, 500, 30, 0.0012)])

        #expect(
            event
                == AgentUsageEvent(
                    turnID: "a", thread: AgentUsageTotals(input: 1000, cached: 800, output: 50, cost: 0.002),
                    turn: AgentUsageTotals(input: 600, cached: 500, output: 30, cost: 0.0012)))
    }

    @Test("全是零也是合法的累计")
    func allZeroTotalsAreValid() {
        #expect(
            AgentUsageEvent.parse(["turnId": "a", "thread": totals(0, 0, 0, 0), "turn": totals(0, 0, 0, 0)]) != nil)
    }

    @Test("回合号缺了、是空串或不是文字，都当没收到")
    func aMissingEmptyOrNonTextTurnIDIsNotAnEvent() {
        #expect(AgentUsageEvent.parse(["thread": totals(), "turn": totals()]) == nil)
        #expect(AgentUsageEvent.parse(["turnId": "", "thread": totals(), "turn": totals()]) == nil)
        #expect(AgentUsageEvent.parse(["turnId": 7, "thread": totals(), "turn": totals()]) == nil)
    }

    @Test("会话或回合的累计缺了、不是对象，都当没收到")
    func aMissingOrMalformedTotalsObjectIsNotAnEvent() {
        #expect(AgentUsageEvent.parse(["turnId": "a", "turn": totals()]) == nil)
        #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals()]) == nil)
        #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals(), "turn": nil]) == nil)
        #expect(AgentUsageEvent.parse(["turnId": "a", "thread": "many", "turn": totals()]) == nil)
    }

    @Test("任何一项是负数、不是数字或带小数的 Token 数，整条都不收")
    func anyBadFigureRejectsTheWholeEvent() {
        for bad in [JSONValue.number(-1), "many", nil, true, 1.5] {
            #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals(bad), "turn": totals()]) == nil)
            #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals(), "turn": totals(1, bad)]) == nil)
            #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals(1, 1, bad), "turn": totals()]) == nil)
        }
        #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals(1, 1, 1, -0.5), "turn": totals()]) == nil)
        #expect(AgentUsageEvent.parse(["turnId": "a", "thread": totals(1, 1, 1, "free"), "turn": totals()]) == nil)
    }

    @Test("参数不是对象时当没收到")
    func paramsThatAreNotAnObjectAreNotAnEvent() {
        #expect(AgentUsageEvent.parse(nil) == nil)
        #expect(AgentUsageEvent.parse("usage") == nil)
        #expect(AgentUsageEvent.parse([1, 2]) == nil)
    }
}
