import Foundation
import OneBoxCore
import OneBoxTestSupport
import Testing

private let eventsPath = "/api/threads/t1/events"
private let fakeGateToken = "4102444800." + String(repeating: "0", count: 64)
private let fakeSessionToken = "FixtureSession_0000000001"

/// StreamRun 在后台读一条事件流，收下每个元素与最后的结局（nil 是服务器正常结束）。
private struct StreamRun<Element: Sendable>: Sendable {
    let received = Collector<Element>()
    let ended = Collector<ApiError?>()
    let task: Task<Void, Never>

    init(_ stream: AsyncThrowingStream<Element, any Error>) {
        let received = received
        let ended = ended
        task = Task {
            do {
                for try await element in stream { received.append(element) }
                ended.append(nil)
            } catch let error as ApiError {
                ended.append(error)
            } catch is CancellationError {
                // 读的一方自己取消了：不是流的失败。
                ended.append(nil)
            } catch {
                ended.append(ApiError(status: -1, message: "抛出的不是 ApiError：\(error)"))
            }
        }
    }

    var finished: Bool { ended.count > 0 }

    /// failure 是流以错误结束时的那个错误；正常结束或还没结束都是 nil。
    var failure: ApiError? { ended.values.first ?? nil }

    /// endedNormally 表示流已经结束，并且没有错误（服务器正常关闭）。
    var endedNormally: Bool { ended.count == 1 && failure == nil }
}

private struct Tick: Decodable, Sendable, Equatable {
    let n: Int
}

private func event(_ json: String, id: Int? = nil) -> String {
    (id.map { "id: \($0)\n" } ?? "") + "data: \(json)\n\n"
}

@Suite("事件流：请求")
struct EventStreamRequestTests {
    @Test("用 GET 读 /api 下的路径，只要事件流，不缓存、不带 Cookie，带上两个令牌")
    func requestsTheStreamTheWayTheServerExpects() async throws {
        let h = APIHarness(gateToken: fakeGateToken, sessionToken: fakeSessionToken)
        h.transport.stub("GET", eventsPath, .stream(StubStream()))

        let run = StreamRun(
            h.api.events(
                "/threads/t1/events", query: [URLQueryItem(name: "after", value: "0")], as: Tick.self))
        #expect(await eventually { h.transport.sent.count == 1 })

        let sent = try #require(h.transport.lastRequest)
        #expect(sent.isStream)
        #expect(sent.method == "GET")
        #expect(sent.url?.absoluteString == "https://box.example.test/api/threads/t1/events?after=0")
        #expect(sent.header("Accept") == "text/event-stream")
        #expect(sent.header("X-Gate-Token") == fakeGateToken)
        #expect(sent.header("Authorization") == "Bearer \(fakeSessionToken)")
        #expect(sent.urlRequest.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(!sent.urlRequest.httpShouldHandleCookies)
        run.task.cancel()
    }

    @Test("响应头一到就报告已连上，那时还没有任何数据")
    func reportsItIsOpenAsSoonAsTheHeadersArrive() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let opened = CallCounter()

        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self, onOpen: { opened.increment() }))

        #expect(await eventually { opened.count == 1 })
        #expect(run.received.count == 0)
        stub.push(event(#"{"n":1}"#))
        #expect(await eventually { run.received.count == 1 })
        #expect(opened.count == 1)
        run.task.cancel()
    }
}

@Suite("事件流：解析")
struct EventStreamParsingTests {
    @Test("每个事件按 JSON 解码交出来，顺序不乱，一块里有几个也都给")
    func deliversEachEventAsDecodedJSON() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))

        stub.push(event(#"{"n":1}"#, id: 1) + event(#"{"n":2}"#, id: 2))
        stub.push(event(#"{"n":3}"#, id: 3))

        #expect(await eventually { run.received.count == 3 })
        #expect(run.received.values == [Tick(n: 1), Tick(n: 2), Tick(n: 3)])
        run.task.cancel()
    }

    @Test("多字节字符被切在两块之间，解码出来仍是原话")
    func doesNotBreakAMultiByteCharacterSplitAcrossChunks() async {
        struct Message: Decodable, Sendable, Equatable { let text: String }
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Message.self))
        let bytes = Array(event(#"{"text":"你好，世界"}"#).utf8)
        let cut = Array(#"data: {"text":"你"#.utf8).count - 1

        stub.push(Data(bytes[..<cut]))
        stub.push(Data(bytes[cut...]))

        #expect(await eventually { run.received.count == 1 })
        #expect(run.received.values == [Message(text: "你好，世界")])
        run.task.cancel()
    }

    @Test("data 不是 JSON 的事件跳过，后面的照常读，流不因此结束")
    func skipsAnEventWhoseDataIsNotJSON() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))

        stub.push("data: {oops\n\n" + event(#"{"n":6}"#))

        #expect(await eventually { run.received.count == 1 })
        #expect(run.received.values == [Tick(n: 6)])
        #expect(!run.finished)
        run.task.cancel()
    }

    @Test("data 是合法 JSON 但形状对不上要的类型，同样跳过")
    func skipsAnEventWhoseShapeDoesNotMatch() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))

        stub.push(event(#"{"n":"not a number"}"#) + event(#"{"n":8}"#))

        #expect(await eventually { run.received.count == 1 })
        #expect(run.received.values == [Tick(n: 8)])
        run.task.cancel()
    }

    @Test("rawEvents 把每个事件的原文交出来，由调用方自己解析")
    func rawEventsHandOverTheText() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.rawEvents("/threads/t1/events"))

        stub.push(event("not json at all") + ": ping\n\n" + event(#"{"n":1}"#))

        #expect(await eventually { run.received.count == 2 })
        #expect(run.received.values == ["not json at all", #"{"n":1}"#])
        run.task.cancel()
    }
}

@Suite("事件流：结束")
struct EventStreamEndingTests {
    @Test("服务器关掉流：正常结束，没有错误")
    func endsWithoutAnErrorWhenTheServerCloses() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))
        stub.push(event(#"{"n":1}"#))

        stub.finish()

        #expect(await eventually { run.finished })
        #expect(run.endedNormally)
        #expect(run.received.count == 1)
    }

    @Test("响应之前就断网：实时连接中断（状态码 0），也不会报「已连上」")
    func reportsANetworkFailureBeforeTheResponse() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .failure(URLError(.notConnectedToInternet)))
        let opened = CallCounter()

        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self, onOpen: { opened.increment() }))

        #expect(await eventually { run.finished })
        #expect(opened.count == 0)
        #expect(run.failure?.status == 0)
        #expect(run.failure?.message == "实时连接中断了")
    }

    @Test("读到一半断掉，同样按实时连接中断说")
    func reportsAReadFailureMidStreamTheSameWay() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))
        stub.push(event(#"{"n":1}"#))

        stub.fail(URLError(.networkConnectionLost))

        #expect(await eventually { run.finished })
        #expect(run.received.values == [Tick(n: 1)])
        #expect(run.failure?.status == 0)
        #expect(run.failure?.message == "实时连接中断了")
    }

    @Test("错误响应：用服务器自己的话，状态码照实给，也不报「已连上」")
    func turnsAnErrorResponseIntoAnApiError() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .apiFailure(status: 404, message: "会话不存在"))
        let opened = CallCounter()

        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self, onOpen: { opened.increment() }))

        #expect(await eventually { run.finished })
        #expect(opened.count == 0)
        #expect(run.failure?.status == 404)
        #expect(run.failure?.message == "会话不存在")
        #expect(h.unauthorized.count == 0)
    }

    @Test("401 交给未授权处理器：登录失效了仍然会回到登录界面")
    func handsA401ToTheUnauthorizedHandler() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .apiFailure(status: 401, message: "请先登录"))

        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))

        #expect(await eventually { run.finished })
        #expect(run.failure?.status == 401)
        #expect(h.unauthorized.count == 1)
    }

    // 页脚读数这类后台小部件的连接：会话过期不该让用户正在填的页面突然跳走，留给用户的下一个操作去发现。
    @Test("声明跳过时，401 只作为错误交给调用方，不触发处理器")
    func leavesA401ToTheCallerWhenToldToSkipTheHandler() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .apiFailure(status: 401, message: "请先登录"))

        let run = StreamRun(
            h.api.events("/threads/t1/events", as: Tick.self, options: StreamOptions(skipUnauthorizedHandler: true)))

        #expect(await eventually { run.finished })
        #expect(run.failure?.status == 401)
        #expect(h.unauthorized.count == 0)
    }

    @Test("读的一方不再读（任务取消）：不再有任何元素，连接也被真正放弃")
    func saysNothingMoreOnceTheConsumerStopsAndAbandonsTheConnection() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))
        #expect(await eventually { h.transport.sent.count == 1 })

        run.task.cancel()
        #expect(await eventually { stub.wasAbandoned })
        stub.push(event(#"{"n":1}"#))
        #expect(await eventually { run.finished })

        #expect(run.received.count == 0)
        #expect(run.failure == nil)
        #expect(await eventually { h.clock.sleeperCount == 0 })
    }

    @Test("响应还没到就取消：安静地结束，不报错，也不留计时器")
    func staysQuietWhenCancelledBeforeTheResponseArrives() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .hang)
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))
        #expect(await h.clock.waitForSleepers(1))

        run.task.cancel()
        #expect(await eventually { run.finished })

        #expect(run.failure == nil)
        #expect(await eventually { h.clock.sleeperCount == 0 })
    }
}

@Suite("事件流：空闲超时")
struct EventStreamIdleTests {
    @Test("什么都没来（连心跳都没有）满了空闲时间就放弃，按实时连接中断说")
    func givesUpWhenNothingArrivesWithinTheIdleTime() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .stream(StubStream()))
        let run = StreamRun(
            h.api.events("/threads/t1/events", as: Tick.self, options: StreamOptions(idleTimeout: .seconds(1))))
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: .milliseconds(999))
        #expect(!run.finished)

        await h.clock.advance(by: .milliseconds(2))
        #expect(await eventually { run.finished })
        #expect(run.failure?.status == 0)
        #expect(run.failure?.message == "实时连接中断了")
    }

    @Test("默认的空闲时间是 45 秒")
    func theDefaultIdleTimeIs45Seconds() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .stream(StubStream()))
        let run = StreamRun(h.api.events("/threads/t1/events", as: Tick.self))
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: .seconds(45) - .milliseconds(1))
        #expect(!run.finished)
        await h.clock.advance(by: .milliseconds(2))

        #expect(await eventually { run.finished })
    }

    @Test("每来一块（光是一条心跳也算）就从头计时：以最后一块的时刻算，不是以连接的时刻")
    func everyChunkRestartsTheClockTheHeartbeatIncluded() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(
            h.api.events("/threads/t1/events", as: Tick.self, options: StreamOptions(idleTimeout: .seconds(1))))
        #expect(await h.clock.waitForSleepers(1))

        for _ in 0..<5 {
            await h.clock.advance(by: .milliseconds(800))
            let before = h.clock.startedSleeps
            stub.push(": ping\n\n")
            // 计时器被重新挂上，说明这一块已被读走；等到了再推进下一轮，否则推进的时间会算在旧计时器头上。
            #expect(await eventually { h.clock.startedSleeps > before })
        }
        #expect(!run.finished)

        // 距离最后一块 999 毫秒：还活着；再过 2 毫秒：断。
        await h.clock.advance(by: .milliseconds(999))
        #expect(!run.finished)
        await h.clock.advance(by: .milliseconds(2))
        #expect(await eventually { run.finished })
    }

    @Test("等响应头的时候也在计时：连上一个迟迟不回话的服务器，同样放弃")
    func theIdleTimeAlsoCoversWaitingForTheResponse() async {
        let h = APIHarness()
        h.transport.stub("GET", eventsPath, .hang)
        let run = StreamRun(
            h.api.events("/threads/t1/events", as: Tick.self, options: StreamOptions(idleTimeout: .seconds(2))))
        #expect(await h.clock.waitForSleepers(1))

        await h.clock.advance(by: .seconds(2))

        #expect(await eventually { run.finished })
        #expect(run.failure?.message == "实时连接中断了")
    }

    @Test("读的一方不再读之后，空闲计时器不会再触发")
    func doesNotFireTheIdleTimerAfterTheConsumerStopped() async {
        let h = APIHarness()
        let stub = StubStream()
        h.transport.stub("GET", eventsPath, .stream(stub))
        let run = StreamRun(
            h.api.events("/threads/t1/events", as: Tick.self, options: StreamOptions(idleTimeout: .seconds(1))))
        #expect(await h.clock.waitForSleepers(1))

        run.task.cancel()
        #expect(await eventually { run.finished })
        await h.clock.advance(by: .seconds(5))

        #expect(h.clock.sleeperCount == 0)
        #expect(run.failure == nil)
    }
}
