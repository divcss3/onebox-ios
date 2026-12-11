import Foundation
import OneBoxCore

/// AgentUsageEvent 是服务器在每次记账之后推来的 `agent/usage`：会话和这个回合最新的累计（对应 Web `usage.ts` 的 `parseUsageEvent`）。
struct AgentUsageEvent: Equatable {
    let turnID: String
    let thread: AgentUsageTotals
    let turn: AgentUsageTotals

    /// parse 读出 `agent/usage` 的参数；缺字段或数字不对就是 nil，当没收到：页面上的数字宁可慢一步也不能显示成乱码。
    /// Token 数是整数（`AgentUsageTotals` 里也是整数）：带小数的算数字不对，与负数、非数字一样不收。
    static func parse(_ params: JSONValue) -> AgentUsageEvent? {
        guard
            let turnID = params["turnId"]?.stringValue, !turnID.isEmpty,
            let thread = totals(params["thread"]), let turn = totals(params["turn"])
        else { return nil }
        return AgentUsageEvent(turnID: turnID, thread: thread, turn: turn)
    }

    private static func totals(_ value: JSONValue?) -> AgentUsageTotals? {
        guard
            let input = count(value?["input"]), let cached = count(value?["cached"]),
            let output = count(value?["output"]),
            let cost = value?["cost"]?.numberValue, cost.isFinite, cost >= 0
        else { return nil }
        return AgentUsageTotals(input: input, cached: cached, output: output, cost: cost)
    }

    private static func count(_ value: JSONValue?) -> Int? {
        guard let count = value?.intValue, count >= 0 else { return nil }
        return count
    }
}
