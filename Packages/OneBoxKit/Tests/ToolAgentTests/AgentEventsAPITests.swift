import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

@testable import ToolAgent

/// 会话事件流的接口：只有假传输层，没有任何测试会连真实的服务器或 Codex。
struct AgentEventsAPITests {
    private let path = "/api/agent/threads/fixture-thread-1/events"

    /// Run 在后台读一条会话事件流，收下每个元素与最后的结局（nil 是服务器正常结束）。
    private struct Run: Sendable {
        let received = Collector<AgentStreamItem>()
        let ended = Collector<ApiError?>()
        let task: Task<Void, Never>

        init(_ stream: AsyncThrowingStream<AgentStreamItem, any Error>) {
            let received = received
            let ended = ended
            task = Task {
                do {
                    for try await item in stream { received.append(item) }
                    ended.append(nil)
                } catch let error as ApiError {
                    ended.append(error)
                } catch {
                    ended.append(ApiError(status: -1, message: "抛出的不是 ApiError：\(error)"))
                }
            }
        }

        var finished: Bool { ended.count > 0 }
        var failure: ApiError? { ended.values.first ?? nil }
    }

    /// frame 是服务器发来的一帧：`data:` 后面是 `{seq, method, params}`。
    private func frame(_ seq: Int, _ method: String, params: String = "{}") -> String {
        #"data: {"seq":\#(seq),"method":"\#(method)","params":\#(params)}"# + "\n\n"
    }

    private func open(_ h: APIHarness, id: String = "fixture-thread-1", epoch: String = "e1", after: Int = 0) -> Run {
        Run(LiveAgentAPI(client: h.api).events(id: id, epoch: epoch, after: after))
    }

    @Test("接流走 GET …/events?epoch=…&after=…，只要事件流，位置按快照给的原样带上")
    func connectsWithTheEpochAndThePositionOfTheSnapshot() async throws {
        let h = APIHarness()
        h.transport.stub("GET", path, .stream(StubStream()))

        let run = open(h, epoch: "fixture-epoch-1", after: 14)
        #expect(await eventually { h.transport.sent.count == 1 })

        let request = try #require(h.transport.lastRequest)
        #expect(request.isStream)
        #expect(request.method == "GET")
        #expect(request.path == path)
        #expect(request.query == "epoch=fixture-epoch-1&after=14")
        #expect(request.header("Accept") == "text/event-stream")
        run.task.cancel()
    }

    @Test("会话号与 epoch 都按不可信的文本编码：路径里不会多出一段，查询里不会多出一个参数")
    func encodesTheThreadAndTheEpochAsUntrustedText() async throws {
        let h = APIHarness()
        h.transport.stub("GET", "/api/agent/threads/a%2Fb%3Fc/events", .stream(StubStream()))

        let run = open(h, id: "a/b?c", epoch: "e&after=9 x", after: 3)
        #expect(await eventually { h.transport.sent.count == 1 })

        let request = try #require(h.transport.lastRequest)
        #expect(request.path == "/api/agent/threads/a%2Fb%3Fc/events")
        #expect(request.query == "epoch=e%26after%3D9%20x&after=3")
        run.task.cancel()
    }

    @Test("响应头一到先送「连上了」，然后事件按先后顺序送来，一块里有几个也都给")
    func reportsOpenedFirstAndThenDeliversTheEventsInOrder() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", path, .stream(stub))
        let run = open(h)

        #expect(await eventually { run.received.count == 1 })
        #expect(run.received.values == [.opened])

        stub.push(frame(1, "turn/started", params: #"{"turn":{"id":"b"}}"#) + frame(2, "item/started"))
        stub.push(frame(3, "agent/usage"))

        #expect(await eventually { run.received.count == 4 })
        #expect(
            run.received.values == [
                .opened,
                .event(AgentStreamEvent(seq: 1, method: "turn/started", params: ["turn": ["id": "b"]])),
                .event(AgentStreamEvent(seq: 2, method: "item/started", params: [:])),
                .event(AgentStreamEvent(seq: 3, method: "agent/usage", params: [:])),
            ])
        run.task.cancel()
    }

    @Test("形状对不上的事件跳过，后面的照常读，流不因此结束")
    func skipsAnEventOfTheWrongShapeAndKeepsReading() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", path, .stream(stub))
        let run = open(h)

        stub.push(#"data: {"seq":"x"}"# + "\n\n" + ": ping\n\n" + frame(5, "item/completed"))

        #expect(await eventually { run.received.count == 2 })
        #expect(run.received.values.last == .event(AgentStreamEvent(seq: 5, method: "item/completed", params: [:])))
        #expect(!run.finished)
        run.task.cancel()
    }

    @Test("服务器关掉流：序列正常结束，没有错误")
    func endsWithoutAnErrorWhenTheServerCloses() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", path, .stream(stub))
        let run = open(h)
        #expect(await eventually { run.received.count == 1 })

        stub.finish()

        #expect(await eventually { run.finished })
        #expect(run.failure == nil)
        #expect(run.received.values == [.opened])
    }

    @Test("服务器回了错误（会话不存在）：用它的原话与状态码结束，没有「连上了」")
    func endsWithTheServersWordsWhenItRefuses() async {
        let h = APIHarness()
        h.transport.stub("GET", path, .apiFailure(status: 404, message: "会话不存在"))

        let run = open(h)

        #expect(await eventually { run.finished })
        #expect(run.failure?.status == 404)
        #expect(run.failure?.message == "会话不存在")
        #expect(run.received.count == 0)
        #expect(h.unauthorized.count == 0)
    }

    @Test("连接断了：按实时连接中断结束（状态码 0）")
    func endsAsAStreamBreakWhenTheConnectionDrops() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", path, .stream(stub))
        let run = open(h)
        #expect(await eventually { run.received.count == 1 })

        stub.fail(URLError(.networkConnectionLost))

        #expect(await eventually { run.finished })
        #expect(run.failure?.status == 0)
        #expect(run.failure?.message == Messages.streamBroken)
    }

    @Test("401 交给未授权处理器：登录失效了仍然会回到登录界面")
    func handsA401ToTheUnauthorizedHandler() async {
        let h = APIHarness()
        h.transport.stub("GET", path, .apiFailure(status: 401, message: Messages.gateRefused))

        let run = open(h)

        #expect(await eventually { run.finished })
        #expect(run.failure?.status == 401)
        #expect(h.unauthorized.count == 1)
    }

    @Test("读的一方不再读（任务取消）：连接被真正放弃，之后到的东西也不再送")
    func abandonsTheConnectionWhenTheReaderStops() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", path, .stream(stub))
        let run = open(h)
        #expect(await eventually { run.received.count == 1 })

        run.task.cancel()
        #expect(await eventually { stub.wasAbandoned })
        stub.push(frame(9, "item/started"))
        #expect(await eventually { run.finished })

        #expect(run.received.count == 1)
        #expect(await eventually { h.clock.sleeperCount == 0 })
    }
}
