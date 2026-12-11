import Foundation
import OneBoxCore
import Testing

@testable import ToolAgent

// 回合、条目与事件的样例：用 `JSONValue` 的字面量直接写 Codex 会发来的形状，与 Web 的 `reducer.test.ts` 逐条对着。数据都是编出来的。

/// event 造一条事件；`threadId` 与 Codex 真实的参数一样每条都带。
func event(_ method: String, _ params: JSONValue = [:], seq: Int = 1) -> AgentStreamEvent {
    var fields: [String: JSONValue] = ["threadId": "t1"]
    if case .object(let given) = params { fields.merge(given) { _, new in new } }
    return AgentStreamEvent(seq: seq, method: method, params: .object(fields))
}

func turnStarted(_ id: String, status: String = "inProgress") -> AgentStreamEvent {
    event("turn/started", ["turn": ["id": .string(id), "status": .string(status), "items": []]])
}

func turnCompleted(_ id: String, status: String = "completed", extra: [String: JSONValue] = [:]) -> AgentStreamEvent {
    var turn: [String: JSONValue] = ["id": .string(id), "status": .string(status), "items": []]
    turn.merge(extra) { _, new in new }
    return event("turn/completed", ["turn": .object(turn)])
}

func itemStarted(_ turnID: String, _ item: JSONValue) -> AgentStreamEvent {
    event("item/started", ["turnId": .string(turnID), "item": item])
}

func itemCompleted(_ turnID: String, _ item: JSONValue) -> AgentStreamEvent {
    event("item/completed", ["turnId": .string(turnID), "item": item])
}

func agentDelta(_ turnID: String, _ itemID: String, _ delta: String) -> AgentStreamEvent {
    event(
        "item/agentMessage/delta", ["turnId": .string(turnID), "itemId": .string(itemID), "delta": .string(delta)])
}

/// userItem 与 agentItem 是 Codex 里一条用户消息与一条回答的原始样子。
func userItem(_ id: String, _ text: String) -> JSONValue {
    [
        "type": "userMessage", "id": .string(id),
        "content": [["type": "text", "text": .string(text), "text_elements": []]],
    ]
}

func agentItem(_ id: String, _ text: String) -> JSONValue {
    ["type": "agentMessage", "id": .string(id), "text": .string(text)]
}

/// rawTurn 是一个持久化的回合。
func rawTurn(_ id: String, status: String = "completed", items: [JSONValue] = []) -> JSONValue {
    ["id": .string(id), "status": .string(status), "items": .array(items)]
}

/// WrongItem 说明条目不是测试预期的种类：该是命令的地方出了别的。
struct WrongItem: Error, CustomStringConvertible {
    let expected: String
    var description: String { "该是\(expected)的条目不是" }
}

/// only 取只有一个回合的列表里的那个回合。
func only(_ turns: [AgentTurn]) throws -> AgentTurn {
    try #require(turns.count == 1 ? turns.first : nil)
}

/// normalized 整理一个回合，整理不出来（没有 id）就是测试失败。
func normalized(_ raw: JSONValue) throws -> AgentTurn {
    try #require(AgentReducer.normalizeTurn(raw))
}

/// makeSnapshot 是打开会话时读到的快照；默认是一个已完成的回合「一 / 回答一」、没有正在进行的事件，从第 10 号事件之后接。
func makeSnapshot(
    thread: AgentThread = makeThread(id: "t1", title: "查磁盘"),
    turns: [JSONValue] = [
        rawTurn("a", items: [userItem("a-u", "一"), agentItem("a-a", "回答一")])
    ], nextCursor: String = "", running: Bool = false, live: AgentLiveView? = nil, usage: AgentUsage = .none,
    epoch: String = "epoch-1", seq: Int = 10
) -> AgentSnapshot {
    AgentSnapshot(
        thread: thread, turns: turns, nextCursor: nextCursor, running: running, live: live, usage: usage, epoch: epoch,
        seq: seq)
}

extension AgentItem {
    /// text 是条目里「文字」那一项；没有文字的条目是空串。
    var text: String {
        switch self {
        case .userMessage(_, let text), .agentMessage(_, let text), .plan(_, let text), .notice(_, let text): text
        default: ""
        }
    }
}

/// texts 摊开所有回合里每个条目的文字，与 Web 测试里的 `textsOf` 一样。
func texts(_ turns: [AgentTurn]) -> [String] {
    turns.flatMap { $0.items.map(\.text) }
}
