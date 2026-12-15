import Foundation
import OneBoxCore
import OneBoxDesign
import OneBoxTestSupport
import Synchronization
import Testing

@testable import ToolAgent

// 会话测试用的假接口与小工具：按剧本回答，不连任何服务器，更不会向真实的 Codex 发消息。

/// ScriptedSessionAPI 是按剧本回答的会话接口：快照、翻页、发消息、停止；能停在半路，也记下被问了什么。
@MainActor
final class ScriptedSessionAPI: AgentSessionAPI {
    /// threadAnswers 是预先排好的几次回答，按先后用掉；用完回到 `threadAnswer`。
    var threadAnswers: [Result<AgentSnapshot, ApiError>] = []
    var threadAnswer: () -> Result<AgentSnapshot, ApiError> = { .success(makeSnapshot()) }
    var turnsAnswers: [Result<AgentTurnsPage, ApiError>] = []
    var turnsAnswer: () -> Result<AgentTurnsPage, ApiError> = {
        .success(AgentTurnsPage(turns: [], nextCursor: "", usage: .none))
    }
    var startAnswer: () -> Result<AgentStartedTurn, ApiError> = { .success(AgentStartedTurn(turnID: "b")) }
    var interruptAnswer: () -> Result<Void, ApiError> = { .success(()) }

    let threadHold = Hold()
    let turnsHold = Hold()
    let startHold = Hold()
    let interruptHold = Hold()

    private(set) var threadCalls: [String] = []
    private(set) var turnsCalls: [TurnsCall] = []
    private(set) var startCalls: [StartCall] = []
    private(set) var interruptCalls: [String] = []

    struct TurnsCall: Equatable {
        let id: String
        let cursor: String
    }

    struct StartCall: Equatable {
        let id: String
        let text: String
        let allowWrite: Bool
    }

    func thread(id: String) async throws -> AgentSnapshot {
        threadCalls.append(id)
        let answer = threadAnswers.isEmpty ? threadAnswer() : threadAnswers.removeFirst()
        await threadHold.wait()
        return try answer.get()
    }

    func turns(id: String, cursor: String) async throws -> AgentTurnsPage {
        turnsCalls.append(TurnsCall(id: id, cursor: cursor))
        let answer = turnsAnswers.isEmpty ? turnsAnswer() : turnsAnswers.removeFirst()
        await turnsHold.wait()
        return try answer.get()
    }

    func startTurn(id: String, text: String, allowWrite: Bool) async throws -> AgentStartedTurn {
        startCalls.append(StartCall(id: id, text: text, allowWrite: allowWrite))
        let answer = startAnswer()
        await startHold.wait()
        return try answer.get()
    }

    func interrupt(id: String) async throws {
        interruptCalls.append(id)
        let answer = interruptAnswer()
        await interruptHold.wait()
        try answer.get()
    }
}

/// ScriptedEvents 是假的事件流：每次「连接」都记下它用的位置，之后由测试决定送什么、什么时候断。
final class ScriptedEvents: AgentEventsAPI, Sendable {
    struct Open: Equatable, Sendable {
        let id: String
        let epoch: String
        let after: Int
    }

    private struct Connection {
        let open: Open
        let continuation: AsyncThrowingStream<AgentStreamItem, any Error>.Continuation
        var closed = false
    }

    private let connections = Mutex<[Connection]>([])

    func events(id: String, epoch: String, after: Int) -> AsyncThrowingStream<AgentStreamItem, any Error> {
        let (stream, continuation) = AsyncThrowingStream<AgentStreamItem, any Error>.makeStream()
        let index = connections.withLock { list -> Int in
            list.append(Connection(open: Open(id: id, epoch: epoch, after: after), continuation: continuation))
            return list.count - 1
        }
        // 读的一方放弃（任务取消、不再读）时记下来：测试靠它确认「旧的连接真的关了」。
        continuation.onTermination = { [self] _ in connections.withLock { $0[index].closed = true } }
        return stream
    }

    /// opens 是每次连接用的位置，按先后。
    var opens: [Open] { connections.withLock { $0.map(\.open) } }
    var count: Int { connections.withLock { $0.count } }

    func isClosed(_ index: Int) -> Bool { connections.withLock { $0[index].closed } }

    private func continuation(_ index: Int?) -> AsyncThrowingStream<AgentStreamItem, any Error>.Continuation {
        connections.withLock { $0[index ?? $0.count - 1].continuation }
    }

    /// yield 往一条连接（默认最后一条）上送东西。
    func yield(_ item: AgentStreamItem, on index: Int? = nil) {
        continuation(index).yield(item)
    }

    /// finish 让一条连接结束：不带错误是服务器正常关闭，带错误是断线或服务器回了失败。
    func finish(on index: Int? = nil, throwing error: (any Error)? = nil) {
        if let error {
            continuation(index).finish(throwing: error)
        } else {
            continuation(index).finish()
        }
    }
}

/// SessionHarness 把一个会话模型与它的假接口、手动时钟放在一起。
@MainActor
final class SessionHarness {
    let api = ScriptedSessionAPI()
    let events = ScriptedEvents()
    let clock = ManualClock()
    let toasts = ToastCenter(clock: ManualClock())
    let session: AgentSessionModel
    private var seq = 100
    private var syncs = 0

    init() {
        session = AgentSessionModel(api: api, stream: events, toasts: toasts, clock: clock)
    }

    /// ev 造一条事件流里的事件，序号一条比一条大；`seq` 给出时用给出的。
    func ev(_ method: String, _ params: JSONValue = [:], seq number: Int? = nil) -> AgentStreamEvent {
        seq += 1
        return event(method, params, seq: number ?? seq)
    }

    /// control 造一条序号为 0 的提示（重取、连接状态），它们不进缓冲。
    func control(_ method: String, _ params: JSONValue = [:]) -> AgentStreamEvent {
        AgentStreamEvent(seq: 0, method: method, params: params)
    }

    /// open 打开会话 t1，快照默认是 `makeSnapshot()`；返回时快照已读完、事件流已连上。
    func open(_ snapshot: AgentSnapshot = makeSnapshot()) async {
        api.threadAnswer = { .success(snapshot) }
        await session.open("t1")
    }

    /// push 往最后一条连接上送一条事件，不等它被处理。
    func push(_ event: AgentStreamEvent, on index: Int? = nil) {
        events.yield(.event(event), on: index)
    }

    /// deliver 送几条事件，并等到它们都被处理过：连接上的东西按序处理，在它们后面再送一条没有意义的用量事件，
    /// 它的效果出现时，前面的就都处理完了。用量事件本身会改 `usage`，所以测用量的用例不走这里。
    func deliver(_ batch: AgentStreamEvent..., on index: Int? = nil) async {
        syncs += 1
        let marker = "~sync\(syncs)"
        for event in batch { events.yield(.event(event), on: index) }
        let zero: JSONValue = ["input": 0, "cached": 0, "output": 0, "cost": 0]
        events.yield(
            .event(
                AgentStreamEvent(
                    seq: 0, method: "agent/usage", params: ["turnId": .string(marker), "thread": zero, "turn": zero])),
            on: index)
        #expect(await eventually { session.usage.turns[marker] != nil })
    }

    /// flush 等「稍后一起画」的计时挂上，再让它走完。
    func flush() async {
        #expect(await clock.waitForSleepers())
        await clock.advance(by: AgentSessionModel.flushInterval)
    }

    /// dropStream 让最后一条连接断掉（断线），并等到重连的计时挂上。
    /// 只数「有人在睡」，分不清是谁：断线前还有没走完的「稍后一起画」时，要先 `flush()`。
    func dropStream(_ error: ApiError = ApiError(status: 0, message: "断了")) async {
        events.finish(throwing: error)
        #expect(await clock.waitForSleepers())
    }
}

func makeTotals(_ input: Int, _ cached: Int, _ output: Int, _ cost: Double) -> AgentUsageTotals {
    AgentUsageTotals(input: input, cached: cached, output: output, cost: cost)
}

/// usageParams 是 `agent/usage` 的参数。
func usageParams(_ turnID: String, thread: AgentUsageTotals, turn: AgentUsageTotals) -> JSONValue {
    func totals(_ value: AgentUsageTotals) -> JSONValue {
        [
            "input": .number(Double(value.input)), "cached": .number(Double(value.cached)),
            "output": .number(Double(value.output)), "cost": .number(value.cost),
        ]
    }
    return ["turnId": .string(turnID), "thread": totals(thread), "turn": totals(turn)]
}
