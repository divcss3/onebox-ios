import Foundation
import OneBoxCore
import Testing

@testable import OneBoxTestSupport

private func request(_ method: String, _ url: String, body: Data? = nil) -> URLRequest {
    var request = URLRequest(url: URL(string: url)!)
    request.httpMethod = method
    request.httpBody = body
    return request
}

@Suite("StubTransport")
struct StubTransportTests {
    @Test("按方法与路径回应预设的响应，并记下收到的请求")
    func answersByMethodAndPathAndRecordsRequests() async throws {
        let transport = StubTransport()
        transport.stub("GET", "/api/items", .ok(["items": [1, 2]]))
        var sent = request("GET", "https://box.example.test/api/items?page=2")
        sent.setValue("abc", forHTTPHeaderField: "X-Test")

        let (data, response) = try await transport.data(for: sent)

        #expect(response.statusCode == 200)
        #expect(response.value(forHTTPHeaderField: "content-type") == "application/json")
        #expect(try JSONDecoder().decode(JSONValue.self, from: data)["data"]?["items"] == [1, 2])
        let recorded = try #require(transport.lastRequest)
        #expect(recorded.method == "GET")
        #expect(recorded.path == "/api/items")
        #expect(recorded.query == "page=2")
        #expect(recorded.header("x-test") == "abc")
        #expect(!recorded.isStream)
    }

    @Test("同一路由设置多个回应时依次给出，最后一个一直重复")
    func queuedAnswersAreServedInOrderAndTheLastRepeats() async throws {
        let transport = StubTransport()
        transport.stub("GET", "/api/x", .apiFailure(status: 500, message: "boom"))
        transport.stub("GET", "/api/x", .ok(1))

        var statuses: [Int] = []
        for _ in 0..<3 {
            statuses.append(
                try await transport.data(for: request("GET", "https://box.example.test/api/x")).1.statusCode)
        }

        #expect(statuses == [500, 200, 200])
    }

    @Test("restub 把这个路由已有的回应整个换掉：测试中途服务器的行为变了（网络恢复、口令被换）")
    func restubReplacesTheQueue() async throws {
        let transport = StubTransport()
        transport.stub("GET", "/api/x", .apiFailure(status: 500, message: "boom"))
        transport.stub("GET", "/api/x", .ok(1))
        #expect(try await transport.data(for: request("GET", "https://box.example.test/api/x")).1.statusCode == 500)

        transport.restub("GET", "/api/x", .apiFailure(status: 404, message: "没了"), .ok(2))
        var statuses: [Int] = []
        for _ in 0..<3 {
            statuses.append(
                try await transport.data(for: request("GET", "https://box.example.test/api/x")).1.statusCode)
        }
        #expect(statuses == [404, 200, 200])
        #expect(transport.sent.count == 4)
    }

    @Test("没有桩的请求抛错并记在 unstubbed 里，方法不同也算没有")
    func unstubbedRequestsFailLoudly() async {
        let transport = StubTransport()
        transport.stub("GET", "/api/x", .ok())

        await #expect(throws: StubTransportError.self) {
            try await transport.data(for: request("POST", "https://box.example.test/api/x"))
        }

        #expect(transport.unstubbed == ["POST /api/x"])
    }

    @Test("failure 让传输层抛出指定的错误")
    func failureThrowsTheGivenError() async {
        let transport = StubTransport()
        transport.stub("GET", "/api/x", .failure(URLError(.notConnectedToInternet)))

        await #expect(throws: URLError.self) {
            try await transport.data(for: request("GET", "https://box.example.test/api/x"))
        }
    }

    @Test("hang 一直不回应，直到被取消")
    func hangWaitsUntilCancelled() async {
        let transport = StubTransport()
        transport.stub("GET", "/api/x", .hang)
        let call = Task { try await transport.data(for: request("GET", "https://box.example.test/api/x")) }
        #expect(await eventually { transport.sent.count == 1 })

        call.cancel()

        let outcome = await call.result
        #expect(throws: CancellationError.self) { _ = try outcome.get() }
    }

    @Test("信封的几种造法：失败信封带状态码、data，原样的 JSON 与文本")
    func envelopeBuilders() async throws {
        let transport = StubTransport()
        transport.stub("GET", "/a", .apiFailure(status: 409, message: "名称已被使用", data: ["field": "code"]))
        transport.stub("GET", "/b", .json(#"{"error":"x"}"#, status: 500))
        transport.stub("GET", "/c", .text("<html>Bad Gateway</html>", status: 502, contentType: "text/html"))

        let failure = try await transport.data(for: request("GET", "https://box.example.test/a"))
        let envelope = try JSONDecoder().decode(JSONValue.self, from: failure.0)
        #expect(failure.1.statusCode == 409)
        #expect(envelope["code"] == 409)
        #expect(envelope["message"]?.stringValue == "名称已被使用")
        #expect(envelope["data"]?["field"]?.stringValue == "code")

        let raw = try await transport.data(for: request("GET", "https://box.example.test/b"))
        #expect(String(decoding: raw.0, as: UTF8.self) == #"{"error":"x"}"#)
        #expect(raw.1.value(forHTTPHeaderField: "Content-Type") == "application/json")

        let page = try await transport.data(for: request("GET", "https://box.example.test/c"))
        #expect(page.1.statusCode == 502)
        #expect(page.1.value(forHTTPHeaderField: "Content-Type") == "text/html")
    }

    @Test("事件流：块按测试喂的边界到达，结束与出错也由测试决定")
    func streamDeliversWhatTheTestPushes() async throws {
        let transport = StubTransport()
        let stub = StubStream()
        transport.stub("GET", "/api/events", .stream(stub))

        let response = try await transport.stream(for: request("GET", "https://box.example.test/api/events"))
        stub.push("data: 1\n")
        stub.push(Data([0x0A]))
        stub.finish()

        var received: [String] = []
        for try await chunk in response.chunks { received.append(String(decoding: chunk, as: UTF8.self)) }
        #expect(response.response.statusCode == 200)
        #expect(received == ["data: 1\n", "\n"])
        #expect(transport.lastRequest?.isStream == true)
    }

    @Test("事件流读到一半可以让它断掉")
    func streamCanFailMidway() async throws {
        let transport = StubTransport()
        let stub = StubStream()
        transport.stub("GET", "/api/events", .stream(stub))
        let response = try await transport.stream(for: request("GET", "https://box.example.test/api/events"))

        stub.push("a")
        stub.fail(URLError(.networkConnectionLost))

        var received = 0
        await #expect(throws: URLError.self) {
            for try await _ in response.chunks { received += 1 }
        }
        #expect(received == 1)
    }

    @Test("读的一方放弃事件流时，桩知道它被放弃了")
    func streamKnowsWhenItWasAbandoned() async throws {
        let transport = StubTransport()
        let stub = StubStream()
        transport.stub("GET", "/api/events", .stream(stub))
        let response = try await transport.stream(for: request("GET", "https://box.example.test/api/events"))
        #expect(!stub.wasAbandoned)

        let reader = Task { for try await _ in response.chunks {} }
        await Task.yield()
        reader.cancel()

        #expect(await eventually { stub.wasAbandoned })
    }

    @Test("事件流请求命中普通回应时，响应体一次送完并结束；普通请求命中事件流的桩要报错")
    func streamAndDataStubsAreInterchangeableOnlyOneWay() async throws {
        let transport = StubTransport()
        transport.stub("GET", "/api/missing", .apiFailure(status: 404, message: "会话不存在"))
        transport.stub("GET", "/api/events", .stream(StubStream()))

        let response = try await transport.stream(for: request("GET", "https://box.example.test/api/missing"))
        var body = Data()
        for try await chunk in response.chunks { body.append(chunk) }
        #expect(response.response.statusCode == 404)
        #expect(try JSONDecoder().decode(JSONValue.self, from: body)["message"]?.stringValue == "会话不存在")

        await #expect(throws: StubTransportError.self) {
            try await transport.data(for: request("GET", "https://box.example.test/api/events"))
        }
    }
}

@Suite("StubCredentials 与 RecordingRequestLog")
struct StubCredentialsTests {
    @Test("令牌由测试给，续期存进来的新门禁令牌会被记下并立即生效")
    func tokensAndRenewals() async {
        let credentials = StubCredentials(gateToken: "gate-1", sessionToken: "session-1")
        #expect(await credentials.gateToken() == "gate-1")
        #expect(await credentials.sessionToken() == "session-1")

        await credentials.store(renewedGateToken: "gate-2")
        credentials.setSessionToken(nil)

        #expect(await credentials.gateToken() == "gate-2")
        #expect(await credentials.sessionToken() == nil)
        #expect(credentials.renewedGateTokens == ["gate-2"])
    }

    @Test("请求记录收集器按先后收下每一条")
    func logCollectorKeepsEntriesInOrder() {
        let log = RecordingRequestLog()

        log.record(RequestLogEntry(method: "GET", path: "/api/a", status: 200, milliseconds: 3))
        log.record(RequestLogEntry(method: "POST", path: "/api/b", status: nil, milliseconds: 9))

        #expect(log.entries.map(\.path) == ["/api/a", "/api/b"])
    }
}

@Suite("Fixture")
struct FixtureTests {
    @Test("夹具目录按源码树里的位置找得到：模拟器里的测试进程能读到主机上的文件")
    func findsTheFixtureRootFromTheSourceTree() throws {
        let root = try Fixture.root()

        #expect(root.lastPathComponent == "Fixtures")
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("_testsupport/sample.json").path))
    }

    @Test("读夹具文件的字节，也能按 JSON 解码成模型")
    func readsAndDecodesAFixture() throws {
        struct Sample: Decodable, Equatable {
            let greeting: String
            let count: Int
        }

        #expect(try Fixture.data("_testsupport/sample.json").isEmpty == false)
        #expect(try Fixture.decode(Sample.self, from: "_testsupport/sample.json") == Sample(greeting: "你好", count: 3))
    }

    @Test("文件不存在时报「夹具文件不存在」，写明是哪一个")
    func reportsAMissingFixture() {
        #expect(throws: Fixture.FixtureError.self) { try Fixture.data("nowhere/none.json") }
    }
}
